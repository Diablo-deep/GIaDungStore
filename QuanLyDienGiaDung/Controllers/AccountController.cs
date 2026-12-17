using System.Security.Claims;
using Microsoft.AspNetCore.Authentication;
using Microsoft.AspNetCore.Authentication.Cookies;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Identity;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using QuanLyDienGiaDung.Common;
using QuanLyDienGiaDung.Data;
using QuanLyDienGiaDung.Models;
using QuanLyDienGiaDung.ViewModels;

namespace QuanLyDienGiaDung.Controllers;

public class AccountController : Controller
{
    private readonly ApplicationDbContext _db;
    private readonly IPasswordHasher<TaiKhoan> _hasher;

    public AccountController(ApplicationDbContext db, IPasswordHasher<TaiKhoan> hasher)
    {
        _db = db;
        _hasher = hasher;
    }

    [HttpGet, AllowAnonymous]
    public IActionResult Login(string? returnUrl = null)
    {
        if (User.Identity?.IsAuthenticated == true)
            return DieuHuongSauDangNhap(User.IsInRole(Roles.QuanTriVien) || User.IsInRole(Roles.NhanVien), returnUrl);

        return View(new LoginViewModel { ReturnUrl = returnUrl });
    }

    [HttpPost, AllowAnonymous, ValidateAntiForgeryToken]
    public async Task<IActionResult> Login(LoginViewModel vm)
    {
        if (!ModelState.IsValid) return View(vm);

        var dangNhap = vm.TenDangNhap.Trim();
        var tk = await _db.TaiKhoan
            .Include(t => t.VaiTro)
            .FirstOrDefaultAsync(t => t.TenDangNhap == dangNhap || t.Email == dangNhap);

        // Cùng một thông báo cho "sai tài khoản" và "sai mật khẩu" để không lộ tài khoản nào tồn tại.
        var matKhauDung = tk != null &&
            _hasher.VerifyHashedPassword(tk, tk.MatKhauHash, vm.MatKhau) != PasswordVerificationResult.Failed;

        if (!matKhauDung)
        {
            ModelState.AddModelError(string.Empty, "Tên đăng nhập hoặc mật khẩu không đúng.");
            return View(vm);
        }

        if (!tk!.TrangThai)
        {
            ModelState.AddModelError(string.Empty, "Tài khoản đã bị khóa. Vui lòng liên hệ quản trị viên.");
            return View(vm);
        }

        var tenVaiTro = tk.VaiTro?.TenVaiTro ?? Roles.KhachHang;

        var claims = new List<Claim>
        {
            new(ClaimTypes.NameIdentifier, tk.MaTaiKhoan.ToString()),
            new(ClaimTypes.Name, tk.HoTen),
            new("TenDangNhap", tk.TenDangNhap),
            new(ClaimTypes.Role, tenVaiTro)
        };
        var identity = new ClaimsIdentity(claims, CookieAuthenticationDefaults.AuthenticationScheme);

        await HttpContext.SignInAsync(
            CookieAuthenticationDefaults.AuthenticationScheme,
            new ClaimsPrincipal(identity),
            new AuthenticationProperties { IsPersistent = vm.GhiNho });

        tk.LanDangNhapCuoi = DateTime.Now;
        await _db.SaveChangesAsync();

        return DieuHuongSauDangNhap(tenVaiTro is Roles.QuanTriVien or Roles.NhanVien, vm.ReturnUrl);
    }


    [HttpGet, AllowAnonymous]
    public IActionResult Register()
    {
        if (User.Identity?.IsAuthenticated == true) return RedirectToAction("Index", "Home");
        return View(new RegisterViewModel());
    }

    [HttpPost, AllowAnonymous, ValidateAntiForgeryToken]
    public async Task<IActionResult> Register(RegisterViewModel vm)
    {
        if (!ModelState.IsValid) return View(vm);

        var tk = new TaiKhoan
        {
            TenDangNhap = vm.TenDangNhap.Trim(), Email = vm.Email.Trim().ToLowerInvariant(),
            HoTen = vm.HoTen.Trim(), SoDienThoai = vm.SoDienThoai.Trim(), MaVaiTro = 3, TrangThai = true
        };
        tk.MatKhauHash = _hasher.HashPassword(tk, vm.MatKhau);

        try
        {
            await _db.Database.ExecuteSqlInterpolatedAsync(
                $"EXEC sp_DangKyKhachHang {tk.TenDangNhap}, {tk.Email}, {tk.MatKhauHash}, {tk.HoTen}, {tk.SoDienThoai}");
            TempData["ThongBao"] = "Đăng ký thành công. Hãy đăng nhập để mua hàng.";
            return RedirectToAction(nameof(Login));
        }
        catch (Microsoft.Data.SqlClient.SqlException ex) when (ex.Number >= 50000)
        {
            ModelState.AddModelError(string.Empty, ex.Message);
        }
        catch (Microsoft.Data.SqlClient.SqlException ex) when (ex.Number is 2601 or 2627)
        {
            ModelState.AddModelError(string.Empty, "Tên đăng nhập, email hoặc số điện thoại đã được sử dụng.");
        }
        return View(vm);
    }

    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> Logout()
    {
        await HttpContext.SignOutAsync(CookieAuthenticationDefaults.AuthenticationScheme);
        return RedirectToAction("Index", "Home");
    }

    [AllowAnonymous]
    public IActionResult AccessDenied() => View();

    private IActionResult DieuHuongSauDangNhap(bool laQuanTri, string? returnUrl)
    {
        // Chỉ chấp nhận returnUrl nội bộ để tránh open-redirect.
        if (!string.IsNullOrEmpty(returnUrl) && Url.IsLocalUrl(returnUrl))
            return Redirect(returnUrl);

        return laQuanTri
            ? RedirectToAction("Index", "Dashboard", new { area = "Admin" })
            : RedirectToAction("Index", "Home");
    }
}
