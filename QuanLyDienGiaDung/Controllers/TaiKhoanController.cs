using System.Data;
using System.Security.Claims;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Identity;
using Microsoft.AspNetCore.Mvc;
using Microsoft.Data.SqlClient;
using Microsoft.EntityFrameworkCore;
using QuanLyDienGiaDung.Common;
using QuanLyDienGiaDung.Data;
using QuanLyDienGiaDung.Models;
using QuanLyDienGiaDung.ViewModels;

namespace QuanLyDienGiaDung.Controllers;

[Authorize(Roles = Roles.KhachHang)]
public class TaiKhoanController : Controller
{
    private readonly ApplicationDbContext _db;
    private readonly IPasswordHasher<TaiKhoan> _hasher;
    public TaiKhoanController(ApplicationDbContext db, IPasswordHasher<TaiKhoan> hasher) { _db = db; _hasher = hasher; }
    private int MaTk => int.Parse(User.FindFirstValue(ClaimTypes.NameIdentifier)!);

    [HttpGet]
    public async Task<IActionResult> Index()
    {
        var tk = await _db.TaiKhoan.AsNoTracking().FirstAsync(x => x.MaTaiKhoan == MaTk);
        return View(new CapNhatTaiKhoanViewModel { HoTen=tk.HoTen, Email=tk.Email, SoDienThoai=tk.SoDienThoai, GioiTinh=tk.GioiTinh, NgaySinh=tk.NgaySinh });
    }

    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> CapNhat(CapNhatTaiKhoanViewModel vm)
    {
        if (!ModelState.IsValid) return View("Index", vm);
        var tk = await _db.TaiKhoan.FirstAsync(x => x.MaTaiKhoan == MaTk);
        var email = vm.Email.Trim().ToLowerInvariant(); var phone = vm.SoDienThoai.Trim();
        if (await _db.TaiKhoan.AnyAsync(x => x.MaTaiKhoan != MaTk && (x.Email == email || x.SoDienThoai == phone)))
        { ModelState.AddModelError("", "Email hoặc số điện thoại đã được tài khoản khác sử dụng."); return View("Index", vm); }
        tk.HoTen=vm.HoTen.Trim(); tk.Email=email; tk.SoDienThoai=phone; tk.GioiTinh=vm.GioiTinh; tk.NgaySinh=vm.NgaySinh;
        await _db.SaveChangesAsync();
        TempData["ThongBao"]="Đã cập nhật thông tin tài khoản.";
        return RedirectToAction(nameof(Index));
    }

    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> DoiMatKhau(DoiMatKhauViewModel vm)
    {
        if (!ModelState.IsValid) { ViewBag.PasswordErrors = ModelState.Values.SelectMany(v=>v.Errors).Select(e=>e.ErrorMessage).ToList(); return await Index(); }
        var tk=await _db.TaiKhoan.FirstAsync(x=>x.MaTaiKhoan==MaTk);
        if (_hasher.VerifyHashedPassword(tk, tk.MatKhauHash, vm.MatKhauHienTai)==PasswordVerificationResult.Failed)
        { TempData["Loi"]="Mật khẩu hiện tại không chính xác."; return RedirectToAction(nameof(Index)); }
        tk.MatKhauHash=_hasher.HashPassword(tk,vm.MatKhauMoi); await _db.SaveChangesAsync();
        TempData["ThongBao"]="Đổi mật khẩu thành công."; return RedirectToAction(nameof(Index));
    }

    [HttpGet]
    public async Task<IActionResult> DonHang(string? trangThai=null)
    {
        var q=_db.DonHang.AsNoTracking().Where(x=>x.MaTaiKhoan==MaTk);
        if (!string.IsNullOrWhiteSpace(trangThai) && TrangThaiDon.TatCa.Contains(trangThai)) q=q.Where(x=>x.TrangThai==trangThai);
        ViewBag.TrangThai=trangThai;
        return View(await q.OrderByDescending(x=>x.NgayDat).ToListAsync());
    }

    [HttpGet]
    public async Task<IActionResult> ChiTietDonHang(int id)
    {
        var don=await _db.DonHang.AsNoTracking().FirstOrDefaultAsync(x=>x.MaDonHang==id && x.MaTaiKhoan==MaTk);
        if(don==null) return NotFound();
        var cn=_db.Database.GetDbConnection(); await _db.Database.OpenConnectionAsync();
        try {
            var items=new List<DonHangSanPhamViewModel>();
            await using(var cmd=cn.CreateCommand()) { cmd.CommandText=@"SELECT ct.MaSanPham, sp.TenSanPham, ct.SoLuong, ct.DonGia, ct.ThanhTien, ha.DuongDanAnh FROM ChiTietDonHang ct JOIN SanPham sp ON sp.MaSanPham=ct.MaSanPham OUTER APPLY (SELECT TOP 1 DuongDanAnh FROM HinhAnhSanPham WHERE MaSanPham=sp.MaSanPham AND LaAnhChinh=1) ha WHERE ct.MaDonHang=@id"; cmd.Parameters.Add(new SqlParameter("@id",id)); await using var rd=await cmd.ExecuteReaderAsync(); while(await rd.ReadAsync()) items.Add(new DonHangSanPhamViewModel { MaSanPham=rd.GetInt32(0), TenSanPham=rd.GetString(1), SoLuong=rd.GetInt32(2), DonGia=rd.GetDecimal(3), ThanhTien=rd.GetDecimal(4), Anh=rd.IsDBNull(5)?"/images/no-image.jpg":rd.GetString(5) }); }
            var history=new List<LichSuDonHangViewModel>();
            await using(var cmd=cn.CreateCommand()) { cmd.CommandText="SELECT TrangThaiMoi, GhiChu, ThoiGian FROM LichSuDonHang WHERE MaDonHang=@id ORDER BY ThoiGian"; cmd.Parameters.Add(new SqlParameter("@id",id)); await using var rd=await cmd.ExecuteReaderAsync(); while(await rd.ReadAsync()) history.Add(new LichSuDonHangViewModel { TrangThai=TrangThaiDon.Ten(rd.GetString(0)), GhiChu=rd.IsDBNull(1)?"":rd.GetString(1), ThoiGian=rd.GetDateTime(2) }); }
            ViewBag.Items=items; ViewBag.History=history;
        } finally { await _db.Database.CloseConnectionAsync(); }
        return View(don);
    }

    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> HuyDon(int id, string lyDo)
    {
        if(string.IsNullOrWhiteSpace(lyDo)) { TempData["Loi"]="Vui lòng nhập lý do hủy đơn."; return RedirectToAction(nameof(ChiTietDonHang),new{id}); }
        try { await _db.Database.ExecuteSqlInterpolatedAsync($"EXEC sp_CapNhatTrangThaiDonHang {id}, {TrangThaiDon.DaHuy}, {MaTk}, {lyDo.Trim()}"); TempData["ThongBao"]="Đã gửi yêu cầu hủy đơn."; }
        catch(SqlException ex) when(ex.Number>=50000) { TempData["Loi"]=ex.Message; }
        return RedirectToAction(nameof(ChiTietDonHang),new{id});
    }
}
