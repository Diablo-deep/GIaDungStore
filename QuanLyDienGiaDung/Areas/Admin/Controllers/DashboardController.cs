using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using QuanLyDienGiaDung.Areas.Admin.Models;
using QuanLyDienGiaDung.Common;
using QuanLyDienGiaDung.Data;

namespace QuanLyDienGiaDung.Areas.Admin.Controllers;

public class DashboardController : AdminControllerBase
{
    private readonly ApplicationDbContext _db;

    public DashboardController(ApplicationDbContext db)
    {
        _db = db;
    }

    public async Task<IActionResult> Index(int? nam)
    {
        var homNay = DateTime.Today;
        var namChon = nam is >= 2000 and <= 2100 ? nam.Value : homNay.Year;
        var dauThang = new DateTime(homNay.Year, homNay.Month, 1);

        var vm = new DashboardViewModel { Nam = namChon };

        // DbContext không an toàn đa luồng => các truy vấn chạy tuần tự.
        vm.TongSanPhamDangBan = await _db.SanPham.CountAsync(p => p.TrangThai);

        vm.SapHetHang = await _db.SanPham.CountAsync(p =>
            p.TrangThai && p.SoLuongTon > 0 && p.SoLuongTon <= DashboardViewModel.NguongSapHet);

        vm.HetHang = await _db.SanPham.CountAsync(p => p.TrangThai && p.SoLuongTon == 0);

        vm.DonChoXacNhan = await _db.DonHang.CountAsync(d => d.TrangThai == TrangThaiDon.ChoXacNhan);

        // Doanh thu chỉ tính đơn ĐÃ GIAO (cùng quy tắc với sp_ThongKeDoanhThuTheoThang).
        vm.DoanhThuThangNay = await _db.DonHang
            .Where(d => d.TrangThai == TrangThaiDon.DaGiao && d.NgayDat >= dauThang)
            .SumAsync(d => (decimal?)d.TongThanhToan) ?? 0m;

        vm.DonTheoTrangThai = await _db.DonHang
            .GroupBy(d => d.TrangThai)
            .Select(g => new { TrangThai = g.Key, SoLuong = g.Count() })
            .ToDictionaryAsync(x => x.TrangThai, x => x.SoLuong);

        var theoThang = await _db.DonHang
            .Where(d => d.TrangThai == TrangThaiDon.DaGiao && d.NgayDat.Year == namChon)
            .GroupBy(d => d.NgayDat.Month)
            .Select(g => new { Thang = g.Key, SoDon = g.Count(), DoanhThu = g.Sum(d => d.TongThanhToan) })
            .ToListAsync();

        // Đủ 12 tháng, tháng không có đơn = 0.
        vm.DoanhThuTheoThang = Enumerable.Range(1, 12)
            .Select(t =>
            {
                var r = theoThang.FirstOrDefault(x => x.Thang == t);
                return new ThongKeThang(t, r?.SoDon ?? 0, r?.DoanhThu ?? 0m);
            })
            .ToList();

        vm.DonMoiNhat = await _db.DonHang
            .AsNoTracking()
            .OrderByDescending(d => d.NgayDat)
            .ThenByDescending(d => d.MaDonHang)
            .Take(8)
            .Select(d => new DonGanDayItem
            {
                MaDonHang = d.MaDonHang,
                SoDonHang = d.SoDonHang,
                TenNguoiNhan = d.TenNguoiNhan,
                NgayDat = d.NgayDat,
                TongThanhToan = d.TongThanhToan,
                TrangThai = d.TrangThai
            })
            .ToListAsync();

        vm.SanPhamSapHet = await _db.SanPham
            .AsNoTracking()
            .Where(p => p.TrangThai && p.SoLuongTon <= DashboardViewModel.NguongSapHet)
            .OrderBy(p => p.SoLuongTon).ThenBy(p => p.TenSanPham)
            .Take(6)
            .Select(p => new SapHetHangItem
            {
                MaSanPham = p.MaSanPham,
                TenSanPham = p.TenSanPham,
                MaSKU = p.MaSKU,
                SoLuongTon = p.SoLuongTon
            })
            .ToListAsync();

        return View(vm);
    }
}
