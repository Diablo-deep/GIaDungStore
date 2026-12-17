using System.Data;
using System.Security.Claims;
using Microsoft.AspNetCore.Mvc;
using Microsoft.Data.SqlClient;
using Microsoft.EntityFrameworkCore;
using QuanLyDienGiaDung.Areas.Admin.Models;
using QuanLyDienGiaDung.Common;
using QuanLyDienGiaDung.Data;

namespace QuanLyDienGiaDung.Areas.Admin.Controllers;

/// <summary>
/// Quản lý đơn hàng của khách: xem danh sách, xem chi tiết, xác nhận, giao hàng, hoàn tất, hủy.
/// Mọi thay đổi trạng thái đều đi qua sp_CapNhatTrangThaiDonHang (kiểm tra luồng hợp lệ,
/// hoàn kho + hoàn lượt mã giảm giá khi hủy, ghi LichSuDonHang).
/// </summary>
public class DonHangController : AdminControllerBase
{
    private const int KichThuocTrang = 15;
    private readonly ApplicationDbContext _db;

    public DonHangController(ApplicationDbContext db)
    {
        _db = db;
    }

    private int MaNguoiThucHien => int.Parse(User.FindFirstValue(ClaimTypes.NameIdentifier)!);

    // ------------------------------------------------------------------ DANH SÁCH
    public async Task<IActionResult> Index(string? q, string? trangThai, string? sapXep, int trang = 1)
    {
        if (!string.IsNullOrWhiteSpace(trangThai) && !TrangThaiDon.TatCa.Contains(trangThai))
            trangThai = null;

        var goc = _db.DonHang.AsNoTracking().AsQueryable();

        // Số đơn theo từng trạng thái (không phụ thuộc bộ lọc trạng thái, để hiện trên các tab).
        var soDon = await goc.GroupBy(d => d.TrangThai)
            .Select(g => new { g.Key, SoLuong = g.Count() })
            .ToDictionaryAsync(x => x.Key, x => x.SoLuong);

        var query = goc;
        if (!string.IsNullOrWhiteSpace(q))
        {
            q = q.Trim();
            query = query.Where(d => d.SoDonHang.Contains(q)
                                     || d.TenNguoiNhan.Contains(q)
                                     || d.SoDienThoaiNhan.Contains(q));
        }
        if (!string.IsNullOrWhiteSpace(trangThai))
            query = query.Where(d => d.TrangThai == trangThai);

        // Sắp xếp danh sách trước khi phân trang.
        query = (sapXep ?? "ngay_moi") switch
        {
            "ngay_cu" => query.OrderBy(d => d.NgayDat).ThenBy(d => d.MaDonHang),
            "ma_tang" => query.OrderBy(d => d.SoDonHang),
            "ma_giam" => query.OrderByDescending(d => d.SoDonHang),
            "gia_tang" => query.OrderBy(d => d.TongThanhToan).ThenByDescending(d => d.NgayDat),
            "gia_giam" => query.OrderByDescending(d => d.TongThanhToan).ThenByDescending(d => d.NgayDat),
            _ => query.OrderByDescending(d => d.NgayDat).ThenByDescending(d => d.MaDonHang)
        };

        var tong = await query.CountAsync();
        var soTrang = Math.Max(1, (int)Math.Ceiling(tong / (double)KichThuocTrang));
        trang = Math.Clamp(trang, 1, soTrang);

        var items = await query
            .Skip((trang - 1) * KichThuocTrang)
            .Take(KichThuocTrang)
            .Select(d => new DonHangListItem
            {
                MaDonHang = d.MaDonHang,
                SoDonHang = d.SoDonHang,
                TenNguoiNhan = d.TenNguoiNhan,
                SoDienThoaiNhan = d.SoDienThoaiNhan,
                NgayDat = d.NgayDat,
                TongThanhToan = d.TongThanhToan,
                PhuongThucThanhToan = d.PhuongThucThanhToan,
                TrangThaiThanhToan = d.TrangThaiThanhToan,
                TrangThai = d.TrangThai
            })
            .ToListAsync();

        return View(new DonHangListViewModel
        {
            KetQua = new PagedResult<DonHangListItem> { Items = items, Page = trang, PageSize = KichThuocTrang, Total = tong },
            Q = q,
            TrangThai = trangThai,
            SapXep = sapXep ?? "ngay_moi",
            SoDonTheoTrangThai = soDon
        });
    }

    // ------------------------------------------------------------------ CHI TIẾT
    public async Task<IActionResult> Details(int id)
    {
        var don = await _db.DonHang.AsNoTracking()
            .Include(d => d.TaiKhoan)
            .FirstOrDefaultAsync(d => d.MaDonHang == id);
        if (don == null) return NotFound();

        var vm = new DonHangDetailsViewModel
        {
            Don = don,
            TenKhach = don.TaiKhoan?.HoTen ?? "",
            EmailKhach = don.TaiKhoan?.Email ?? ""
        };

        var cn = _db.Database.GetDbConnection();
        await _db.Database.OpenConnectionAsync();
        try
        {
            await using (var cmd = cn.CreateCommand())
            {
                cmd.CommandText = @"SELECT ct.MaSanPham, sp.TenSanPham, sp.MaSKU, ct.SoLuong, ct.DonGia, ct.ThanhTien, ha.DuongDanAnh
                                    FROM ChiTietDonHang ct
                                    JOIN SanPham sp ON sp.MaSanPham = ct.MaSanPham
                                    OUTER APPLY (SELECT TOP 1 DuongDanAnh FROM HinhAnhSanPham
                                                 WHERE MaSanPham = sp.MaSanPham AND LaAnhChinh = 1) ha
                                    WHERE ct.MaDonHang = @id
                                    ORDER BY sp.TenSanPham";
                cmd.Parameters.Add(new SqlParameter("@id", id));
                await using var rd = await cmd.ExecuteReaderAsync();
                while (await rd.ReadAsync())
                {
                    vm.SanPham.Add(new DonHangSanPhamItem
                    {
                        MaSanPham = rd.GetInt32(0),
                        TenSanPham = rd.GetString(1),
                        MaSKU = rd.GetString(2),
                        SoLuong = rd.GetInt32(3),
                        DonGia = rd.GetDecimal(4),
                        ThanhTien = rd.GetDecimal(5),
                        Anh = rd.IsDBNull(6) ? "/images/no-image.jpg" : rd.GetString(6)
                    });
                }
            }

            await using (var cmd = cn.CreateCommand())
            {
                cmd.CommandText = @"SELECT ls.TrangThaiCu, ls.TrangThaiMoi, tk.HoTen, ls.GhiChu, ls.ThoiGian
                                    FROM LichSuDonHang ls
                                    LEFT JOIN TaiKhoan tk ON tk.MaTaiKhoan = ls.MaTaiKhoan
                                    WHERE ls.MaDonHang = @id
                                    ORDER BY ls.ThoiGian, ls.MaLichSu";
                cmd.Parameters.Add(new SqlParameter("@id", id));
                await using var rd = await cmd.ExecuteReaderAsync();
                while (await rd.ReadAsync())
                {
                    vm.LichSu.Add(new DonHangLichSuItem
                    {
                        TrangThaiCu = rd.IsDBNull(0) ? null : rd.GetString(0),
                        TrangThaiMoi = rd.GetString(1),
                        NguoiThucHien = rd.IsDBNull(2) ? "Hệ thống" : rd.GetString(2),
                        GhiChu = rd.IsDBNull(3) ? null : rd.GetString(3),
                        ThoiGian = rd.GetDateTime(4)
                    });
                }
            }
        }
        finally
        {
            await _db.Database.CloseConnectionAsync();
        }

        return View(vm);
    }

    // ------------------------------------------------------------------ ĐỔI TRẠNG THÁI
    /// <param name="trangThai">DaXacNhan | DangGiao | DaGiao | DaHuy</param>
    /// <param name="ghiChu">Bắt buộc khi hủy (lý do hủy); tùy chọn ở các bước còn lại.</param>
    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> CapNhatTrangThai(int id, string trangThai, string? ghiChu, string? returnUrl)
    {
        // Không cho "đặt lại" về ChoXacNhan; stored procedure cũng chặn nhưng lọc sớm cho thông báo rõ ràng.
        if (trangThai == TrangThaiDon.ChoXacNhan || !TrangThaiDon.TatCa.Contains(trangThai))
        {
            TempData["Loi"] = "Trạng thái đơn hàng không hợp lệ.";
            return Quay(id, returnUrl);
        }

        ghiChu = string.IsNullOrWhiteSpace(ghiChu) ? null : ghiChu.Trim();
        if (trangThai == TrangThaiDon.DaHuy && ghiChu == null)
        {
            TempData["Loi"] = "Vui lòng nhập lý do hủy đơn.";
            return Quay(id, returnUrl);
        }
        if (ghiChu is { Length: > 300 }) ghiChu = ghiChu[..300];

        try
        {
            await _db.Database.ExecuteSqlRawAsync(
                "EXEC sp_CapNhatTrangThaiDonHang @MaDonHang, @TrangThaiMoi, @MaNguoiThucHien, @GhiChu",
                new SqlParameter("@MaDonHang", SqlDbType.Int) { Value = id },
                new SqlParameter("@TrangThaiMoi", SqlDbType.VarChar, 20) { Value = trangThai },
                new SqlParameter("@MaNguoiThucHien", SqlDbType.Int) { Value = MaNguoiThucHien },
                new SqlParameter("@GhiChu", SqlDbType.NVarChar, 300) { Value = (object?)ghiChu ?? DBNull.Value });

            TempData["ThongBao"] = trangThai switch
            {
                TrangThaiDon.DaXacNhan => "Đã xác nhận đơn hàng.",
                TrangThaiDon.DangGiao => "Đã chuyển đơn sang trạng thái đang giao.",
                TrangThaiDon.DaGiao => "Đã ghi nhận giao hàng thành công.",
                TrangThaiDon.DaHuy => "Đã hủy đơn hàng (tồn kho và mã giảm giá đã được hoàn lại).",
                _ => "Đã cập nhật đơn hàng."
            };
        }
        catch (SqlException ex) when (ex.Number >= 50000)
        {
            TempData["Loi"] = ex.Message; // lỗi nghiệp vụ tiếng Việt từ stored procedure
        }

        return Quay(id, returnUrl);
    }

    private IActionResult Quay(int id, string? returnUrl) =>
        Url.IsLocalUrl(returnUrl) ? LocalRedirect(returnUrl!) : RedirectToAction(nameof(Details), new { id });
}
