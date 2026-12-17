using System.Data;
using System.Data.Common;
using System.Security.Claims;
using Microsoft.AspNetCore.Mvc;
using Microsoft.Data.SqlClient;
using Microsoft.EntityFrameworkCore;
using QuanLyDienGiaDung.Areas.Admin.Models;
using QuanLyDienGiaDung.Data;

namespace QuanLyDienGiaDung.Areas.Admin.Controllers;

/// <summary>
/// Nhập kho: xem danh sách phiếu nhập, xem chi tiết, lập phiếu nhập mới.
/// Lập phiếu = INSERT PhieuNhap + gọi sp_NhapKho cho từng dòng hàng (sp tự cộng dồn
/// ChiTietPhieuNhap và tăng SanPham.SoLuongTon), tất cả trong MỘT transaction:
/// một dòng lỗi thì cả phiếu không được lưu.
/// Các bảng NhaCungCap / PhieuNhap / ChiTietPhieuNhap chưa có entity EF (PhieuNhap có cột tính toán
/// SoPhieuNhap, ChiTietPhieuNhap có ThanhTien) nên đọc bằng SQL có tham số, giống trang chi tiết đơn hàng.
/// </summary>
public class NhapKhoController : AdminControllerBase
{
    private readonly ApplicationDbContext _db;

    public NhapKhoController(ApplicationDbContext db)
    {
        _db = db;
    }

    private int MaNguoiThucHien => int.Parse(User.FindFirstValue(ClaimTypes.NameIdentifier)!);

    // ------------------------------------------------------------------ DANH SÁCH
    public async Task<IActionResult> Index(int? maNhaCungCap)
    {
        var vm = new PhieuNhapListViewModel
        {
            MaNhaCungCap = maNhaCungCap,
            NhaCungCap = await LayNhaCungCap(chiDangHopTac: false),
            DanhSach = await TruyVan(
                @"SELECT TOP 200 pn.MaPhieuNhap, pn.SoPhieuNhap, pn.NgayNhap, ncc.TenNhaCungCap, tk.HoTen,
                         COUNT(ct.MaSanPham), ISNULL(SUM(ct.SoLuong), 0), ISNULL(SUM(ct.ThanhTien), 0), pn.GhiChu
                  FROM PhieuNhap pn
                  JOIN NhaCungCap ncc ON ncc.MaNhaCungCap = pn.MaNhaCungCap
                  JOIN TaiKhoan tk    ON tk.MaTaiKhoan = pn.MaTaiKhoan
                  LEFT JOIN ChiTietPhieuNhap ct ON ct.MaPhieuNhap = pn.MaPhieuNhap
                  WHERE @ncc IS NULL OR pn.MaNhaCungCap = @ncc
                  GROUP BY pn.MaPhieuNhap, pn.SoPhieuNhap, pn.NgayNhap, ncc.TenNhaCungCap, tk.HoTen, pn.GhiChu
                  ORDER BY pn.NgayNhap DESC, pn.MaPhieuNhap DESC",
                DocPhieu,
                new SqlParameter("@ncc", SqlDbType.Int) { Value = (object?)maNhaCungCap ?? DBNull.Value })
        };
        return View(vm);
    }

    // ------------------------------------------------------------------ CHI TIẾT
    public async Task<IActionResult> Details(int id)
    {
        var dau = await TruyVan(
            @"SELECT pn.MaPhieuNhap, pn.SoPhieuNhap, pn.NgayNhap, ncc.TenNhaCungCap, tk.HoTen,
                     (SELECT COUNT(*) FROM ChiTietPhieuNhap WHERE MaPhieuNhap = pn.MaPhieuNhap),
                     ISNULL((SELECT SUM(SoLuong) FROM ChiTietPhieuNhap WHERE MaPhieuNhap = pn.MaPhieuNhap), 0),
                     ISNULL((SELECT SUM(ThanhTien) FROM ChiTietPhieuNhap WHERE MaPhieuNhap = pn.MaPhieuNhap), 0),
                     pn.GhiChu, ncc.NguoiLienHe, ncc.SoDienThoai
              FROM PhieuNhap pn
              JOIN NhaCungCap ncc ON ncc.MaNhaCungCap = pn.MaNhaCungCap
              JOIN TaiKhoan tk    ON tk.MaTaiKhoan = pn.MaTaiKhoan
              WHERE pn.MaPhieuNhap = @id",
            rd => new PhieuNhapDetailsViewModel
            {
                Phieu = DocPhieu(rd),
                NguoiLienHe = rd.IsDBNull(9) ? null : rd.GetString(9),
                SoDienThoaiNcc = rd.GetString(10)
            },
            new SqlParameter("@id", id));
        if (dau.Count == 0) return NotFound();

        var vm = dau[0];
        vm.Dong = await TruyVan(
            @"SELECT ct.MaSanPham, sp.TenSanPham, sp.MaSKU, ct.SoLuong, ct.GiaNhap, sp.SoLuongTon
              FROM ChiTietPhieuNhap ct
              JOIN SanPham sp ON sp.MaSanPham = ct.MaSanPham
              WHERE ct.MaPhieuNhap = @id
              ORDER BY sp.TenSanPham",
            rd => new DongNhapKho
            {
                MaSanPham = rd.GetInt32(0),
                TenSanPham = rd.GetString(1),
                MaSKU = rd.GetString(2),
                SoLuong = rd.GetInt32(3),
                GiaNhap = rd.GetDecimal(4),
                TonSauNhap = rd.GetInt32(5)
            },
            new SqlParameter("@id", id));
        return View(vm);
    }

    // ------------------------------------------------------------------ LẬP PHIẾU
    [HttpGet]
    public async Task<IActionResult> Create()
    {
        var vm = new PhieuNhapFormViewModel { Dong = { new DongNhapKho() } };
        await NapDanhMuc(vm);
        return View(vm);
    }

    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> Create(PhieuNhapFormViewModel vm)
    {
        // Bỏ các dòng trống (chưa chọn sản phẩm) mà người dùng để lại trên form.
        vm.Dong = vm.Dong.Where(d => d.MaSanPham > 0).ToList();
        ModelState.Clear();
        TryValidateModel(vm);

        if (vm.Dong.Count == 0)
            ModelState.AddModelError("", "Phiếu nhập phải có ít nhất 1 sản phẩm.");

        if (vm.MaNhaCungCap is int ncc &&
            !(await LayNhaCungCap(chiDangHopTac: true)).Any(x => x.Ma == ncc))
            ModelState.AddModelError(nameof(vm.MaNhaCungCap), "Nhà cung cấp không tồn tại hoặc đã ngừng hợp tác.");

        if (!ModelState.IsValid)
        {
            await NapDanhMuc(vm);
            if (vm.Dong.Count == 0) vm.Dong.Add(new DongNhapKho());
            return View(vm);
        }

        var ghiChu = string.IsNullOrWhiteSpace(vm.GhiChu) ? null : vm.GhiChu.Trim();
        await using var tx = await _db.Database.BeginTransactionAsync();
        try
        {
            var maPhieu = new SqlParameter("@MaPhieuNhap", SqlDbType.Int) { Direction = ParameterDirection.Output };
            await _db.Database.ExecuteSqlRawAsync(
                @"INSERT INTO PhieuNhap (MaNhaCungCap, MaTaiKhoan, GhiChu) VALUES (@Ncc, @Tk, @GhiChu);
                  SET @MaPhieuNhap = SCOPE_IDENTITY();",
                new SqlParameter("@Ncc", SqlDbType.Int) { Value = vm.MaNhaCungCap!.Value },
                new SqlParameter("@Tk", SqlDbType.Int) { Value = MaNguoiThucHien },
                new SqlParameter("@GhiChu", SqlDbType.NVarChar, 500) { Value = (object?)ghiChu ?? DBNull.Value },
                maPhieu);
            var id = (int)maPhieu.Value;

            foreach (var d in vm.Dong)
            {
                await _db.Database.ExecuteSqlRawAsync(
                    "EXEC sp_NhapKho @MaPhieuNhap, @MaSanPham, @SoLuong, @GiaNhap",
                    new SqlParameter("@MaPhieuNhap", SqlDbType.Int) { Value = id },
                    new SqlParameter("@MaSanPham", SqlDbType.Int) { Value = d.MaSanPham },
                    new SqlParameter("@SoLuong", SqlDbType.Int) { Value = d.SoLuong },
                    new SqlParameter("@GiaNhap", SqlDbType.Decimal) { Precision = 18, Scale = 0, Value = d.GiaNhap });
            }

            await tx.CommitAsync();
            TempData["ThongBao"] = $"Đã lập phiếu nhập PN{id:000000} ({vm.Dong.Count} sản phẩm, {vm.Dong.Sum(d => d.SoLuong):N0} đơn vị). Tồn kho đã được cập nhật.";
            return RedirectToAction(nameof(Details), new { id });
        }
        catch (SqlException ex)
        {
            // sp_NhapKho đã ROLLBACK khi lỗi => transaction ngoài có thể đã kết thúc; rollback lần nữa cho chắc.
            try { await tx.RollbackAsync(); } catch (InvalidOperationException) { }
            ModelState.AddModelError("", ex.Number >= 50000 ? ex.Message : "Không lưu được phiếu nhập: " + ex.Message);
            await NapDanhMuc(vm);
            return View(vm);
        }
    }

    // ------------------------------------------------------------------ HÀM PHỤ
    private async Task NapDanhMuc(PhieuNhapFormViewModel vm)
    {
        vm.NhaCungCap = await LayNhaCungCap(chiDangHopTac: true);
        vm.SanPham = await TruyVan(
            @"SELECT sp.MaSanPham, sp.TenSanPham, sp.MaSKU, sp.SoLuongTon, ISNULL(g.GiaNhap, 0)
              FROM SanPham sp
              OUTER APPLY (SELECT TOP 1 ct.GiaNhap
                           FROM ChiTietPhieuNhap ct JOIN PhieuNhap pn ON pn.MaPhieuNhap = ct.MaPhieuNhap
                           WHERE ct.MaSanPham = sp.MaSanPham
                           ORDER BY pn.NgayNhap DESC, pn.MaPhieuNhap DESC) g
              WHERE sp.TrangThai = 1
              ORDER BY sp.TenSanPham",
            rd => new SanPhamLuaChon
            {
                MaSanPham = rd.GetInt32(0),
                TenSanPham = rd.GetString(1),
                MaSKU = rd.GetString(2),
                SoLuongTon = rd.GetInt32(3),
                GiaNhapGanNhat = rd.GetDecimal(4)
            });
    }

    private Task<List<LuaChon>> LayNhaCungCap(bool chiDangHopTac) => TruyVan(
        "SELECT MaNhaCungCap, TenNhaCungCap FROM NhaCungCap WHERE @tatCa = 1 OR TrangThai = 1 ORDER BY TenNhaCungCap",
        rd => new LuaChon { Ma = rd.GetInt32(0), Ten = rd.GetString(1) },
        new SqlParameter("@tatCa", SqlDbType.Bit) { Value = !chiDangHopTac });

    private static PhieuNhapItem DocPhieu(DbDataReader rd) => new()
    {
        MaPhieuNhap = rd.GetInt32(0),
        SoPhieuNhap = rd.GetString(1),
        NgayNhap = rd.GetDateTime(2),
        TenNhaCungCap = rd.GetString(3),
        NguoiLap = rd.GetString(4),
        SoMatHang = rd.GetInt32(5),
        TongSoLuong = rd.GetInt32(6),
        TongTien = rd.GetDecimal(7),
        GhiChu = rd.IsDBNull(8) ? null : rd.GetString(8)
    };

    /// <summary>Chạy một câu SELECT có tham số và đọc từng dòng thành đối tượng.</summary>
    private async Task<List<T>> TruyVan<T>(string sql, Func<DbDataReader, T> doc, params SqlParameter[] thamSo)
    {
        var ketQua = new List<T>();
        var cn = _db.Database.GetDbConnection();
        await _db.Database.OpenConnectionAsync();
        try
        {
            await using var cmd = cn.CreateCommand();
            cmd.CommandText = sql;
            cmd.Parameters.AddRange(thamSo);
            await using var rd = await cmd.ExecuteReaderAsync();
            while (await rd.ReadAsync()) ketQua.Add(doc(rd));
        }
        finally
        {
            await _db.Database.CloseConnectionAsync();
        }
        return ketQua;
    }
}
