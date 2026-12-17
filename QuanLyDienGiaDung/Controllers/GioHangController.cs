using System.Data;
using System.Security.Claims;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.Data.SqlClient;
using Microsoft.EntityFrameworkCore;
using QuanLyDienGiaDung.Common;
using QuanLyDienGiaDung.Data;
using QuanLyDienGiaDung.ViewModels;

namespace QuanLyDienGiaDung.Controllers;

/// <summary>Giỏ hàng của khách. Chỉ vai trò KhachHang (nhân viên/quản trị không mua hàng).</summary>
[Authorize(Roles = Roles.KhachHang)]
public class GioHangController : Controller
{
    private const int SoLuongToiDa = 99; // khớp CK_GioHang_SoLuong

    private readonly ApplicationDbContext _db;

    public GioHangController(ApplicationDbContext db)
    {
        _db = db;
    }

    private int MaTaiKhoan => int.Parse(User.FindFirstValue(ClaimTypes.NameIdentifier)!);

    public async Task<IActionResult> Index()
    {
        var maTk = MaTaiKhoan;

        var items = await _db.GioHang
            .AsNoTracking()
            .Where(g => g.MaTaiKhoan == maTk)
            .OrderByDescending(g => g.NgayThem)
            .Select(g => new GioHangItem
            {
                MaSanPham = g.MaSanPham,
                TenSanPham = g.SanPham!.TenSanPham,
                AnhChinh = g.SanPham.HinhAnh.Where(h => h.LaAnhChinh).Select(h => h.DuongDanAnh).FirstOrDefault(),
                // cùng công thức giá với sp_DatHang: COALESCE(GiaKhuyenMai, GiaBan)
                DonGia = g.SanPham.GiaKhuyenMai ?? g.SanPham.GiaBan,
                SoLuong = g.SoLuong,
                SoLuongTon = g.SanPham.SoLuongTon,
                ConBan = g.SanPham.TrangThai
            })
            .ToListAsync();

        return View(new GioHangViewModel { Items = items });
    }

    // Thêm vào giỏ: sp_ThemVaoGioHang tự cộng dồn nếu đã có và kiểm tra tồn kho.

    [HttpGet]
    public async Task<IActionResult> Checkout()
    {
        var maTk = MaTaiKhoan;
        var coHang = await _db.GioHang.AnyAsync(g => g.MaTaiKhoan == maTk);
        if (!coHang)
        {
            TempData["Loi"] = "Giỏ hàng đang trống.";
            return RedirectToAction(nameof(Index));
        }

        var tk = await _db.TaiKhoan.AsNoTracking().FirstOrDefaultAsync(t => t.MaTaiKhoan == maTk);
        return View(new CheckoutViewModel
        {
            TenNguoiNhan = tk?.HoTen ?? "",
            SoDienThoai = tk?.SoDienThoai ?? ""
        });
    }

    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> Checkout(CheckoutViewModel vm)
    {
        if (!ModelState.IsValid) return View(vm);

        var maTk = MaTaiKhoan;
        var connection = _db.Database.GetDbConnection();
        await _db.Database.OpenConnectionAsync();

        try
        {
            int maDiaChi;
            await using (var cmd = connection.CreateCommand())
            {
                cmd.CommandText = @"INSERT INTO DiaChi (MaTaiKhoan, TenNguoiNhan, SoDienThoai, DiaChiChiTiet, PhuongXa, TinhThanh, LaMacDinh)
                                   VALUES (@tk, @ten, @sdt, @dc, @px, @tt, CASE WHEN NOT EXISTS (SELECT 1 FROM DiaChi WHERE MaTaiKhoan=@tk) THEN 1 ELSE 0 END);
                                   SELECT CAST(SCOPE_IDENTITY() AS INT);";
                cmd.Parameters.Add(new SqlParameter("@tk", maTk));
                cmd.Parameters.Add(new SqlParameter("@ten", vm.TenNguoiNhan.Trim()));
                cmd.Parameters.Add(new SqlParameter("@sdt", vm.SoDienThoai.Trim()));
                cmd.Parameters.Add(new SqlParameter("@dc", vm.DiaChiChiTiet.Trim()));
                cmd.Parameters.Add(new SqlParameter("@px", vm.PhuongXa.Trim()));
                cmd.Parameters.Add(new SqlParameter("@tt", vm.TinhThanh.Trim()));
                maDiaChi = Convert.ToInt32(await cmd.ExecuteScalarAsync());
            }

            int maDonHang;
            await using (var cmd = connection.CreateCommand())
            {
                cmd.CommandText = "sp_DatHang";
                cmd.CommandType = CommandType.StoredProcedure;
                cmd.Parameters.Add(new SqlParameter("@MaTaiKhoan", maTk));
                cmd.Parameters.Add(new SqlParameter("@MaDiaChi", maDiaChi));
                cmd.Parameters.Add(new SqlParameter("@PhuongThucThanhToan", vm.PhuongThucThanhToan));
                cmd.Parameters.Add(new SqlParameter("@MaCodeKhuyenMai", string.IsNullOrWhiteSpace(vm.MaCodeKhuyenMai) ? DBNull.Value : vm.MaCodeKhuyenMai.Trim()));
                cmd.Parameters.Add(new SqlParameter("@GhiChu", string.IsNullOrWhiteSpace(vm.GhiChu) ? DBNull.Value : vm.GhiChu.Trim()));
                var output = new SqlParameter("@MaDonHang", SqlDbType.Int) { Direction = ParameterDirection.Output };
                cmd.Parameters.Add(output);

                await cmd.ExecuteNonQueryAsync();
                maDonHang = Convert.ToInt32(output.Value);
            }

            // Nếu chọn thanh toán chuyển khoản QR -> chuyển sang trang quét mã QR giả lập
            if (string.Equals(vm.PhuongThucThanhToan, "QR", StringComparison.OrdinalIgnoreCase))
            {
                return RedirectToAction(nameof(ThanhToanQR), new { id = maDonHang });
            }

            TempData["ThongBao"] = $"Đặt hàng thành công! Mã đơn hàng: {maDonHang}";
            return RedirectToAction(nameof(Index), "Home");
        }
        catch (SqlException ex) when (ex.Number >= 50000)
        {
            TempData["Loi"] = ex.Message;
            return View(vm);
        }
        finally
        {
            await _db.Database.CloseConnectionAsync();
        }
    }

    [HttpGet]
    public async Task<IActionResult> ThanhToanQR(int id)
    {
        var donHang = await _db.DonHang
            .AsNoTracking()
            .FirstOrDefaultAsync(d => d.MaDonHang == id);

        if (donHang == null) return NotFound();

        string bankId = "MB"; // Mã ngân hàng: MB, VCB, TCB, ACB, BIDV, VTB...
        string accountNo = "0123456789";
        string accountName = "CUA HANG DIEN GIA DUNG";
        decimal amount = donHang.TongThanhToan;
        string maHienThi = string.IsNullOrWhiteSpace(donHang.SoDonHang) ? $"DH{donHang.MaDonHang}" : donHang.SoDonHang;
        string description = $"THANHTOAN {maHienThi}";

        string qrUrl = $"https://img.vietqr.io/image/{bankId}-{accountNo}-compact2.png" +
                       $"?amount={(long)amount}&addInfo={Uri.EscapeDataString(description)}&accountName={Uri.EscapeDataString(accountName)}";

        ViewBag.QrUrl = qrUrl;
        ViewBag.BankName = "MB Bank (Ngân hàng Quân Đội)";
        ViewBag.AccountNo = accountNo;
        ViewBag.AccountName = accountName;
        ViewBag.MaHienThi = maHienThi;
        ViewBag.Description = description;

        return View(donHang);
    }

    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> XacNhanChuyenKhoanGiaLap(int maDonHang)
    {
        var donHang = await _db.DonHang.FirstOrDefaultAsync(d => d.MaDonHang == maDonHang);
        if (donHang != null)
        {
            donHang.TrangThaiThanhToan = "DaThanhToan";
            donHang.NgayCapNhat = DateTime.Now;
            await _db.SaveChangesAsync();
        }

        TempData["ThongBao"] = $"Đã xác nhận thanh toán chuyển khoản (giả lập) cho đơn hàng #{maDonHang}!";
        return RedirectToAction(nameof(Index), "Home");
    }

    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> Them(int maSanPham, int soLuong = 1, string? returnUrl = null)
    {
        try
        {
            await _db.Database.ExecuteSqlInterpolatedAsync(
                $"EXEC sp_ThemVaoGioHang {MaTaiKhoan}, {maSanPham}, {soLuong}");
            TempData["ThongBao"] = "Đã thêm sản phẩm vào giỏ hàng.";
        }
        catch (SqlException ex) when (ex.Number >= 50000)
        {
            TempData["Loi"] = ex.Message;      // lỗi nghiệp vụ tiếng Việt từ stored procedure
        }
        catch (SqlException ex) when (ex.Number == 547)
        {
            TempData["Loi"] = $"Không thể thêm vào giỏ (mỗi sản phẩm tối đa {SoLuongToiDa}).";
        }

        return Url.IsLocalUrl(returnUrl) ? LocalRedirect(returnUrl!) : RedirectToAction(nameof(Index));
    }

    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> CapNhat(int maSanPham, int soLuong)
    {
        var maTk = MaTaiKhoan;

        var dong = await _db.GioHang.FirstOrDefaultAsync(g => g.MaTaiKhoan == maTk && g.MaSanPham == maSanPham);
        if (dong == null) return RedirectToAction(nameof(Index));

        if (soLuong < 1 || soLuong > SoLuongToiDa)
        {
            TempData["Loi"] = $"Số lượng phải từ 1 đến {SoLuongToiDa}.";
            return RedirectToAction(nameof(Index));
        }

        var ton = await _db.SanPham
            .Where(p => p.MaSanPham == maSanPham && p.TrangThai)
            .Select(p => p.SoLuongTon)
            .FirstOrDefaultAsync();

        if (soLuong > ton)
        {
            TempData["Loi"] = ton > 0
                ? $"Sản phẩm chỉ còn {ton} trong kho."
                : "Sản phẩm đã hết hàng hoặc ngừng kinh doanh.";
            return RedirectToAction(nameof(Index));
        }

        dong.SoLuong = soLuong;
        await _db.SaveChangesAsync();
        return RedirectToAction(nameof(Index));
    }

    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> Xoa(int maSanPham)
    {
        var maTk = MaTaiKhoan;
        await _db.GioHang
            .Where(g => g.MaTaiKhoan == maTk && g.MaSanPham == maSanPham)
            .ExecuteDeleteAsync();

        TempData["ThongBao"] = "Đã xóa sản phẩm khỏi giỏ hàng.";
        return RedirectToAction(nameof(Index));
    }
}