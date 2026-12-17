using System.Text.Json;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.Rendering;
using Microsoft.EntityFrameworkCore;
using QuanLyDienGiaDung.Areas.Admin.Models;
using QuanLyDienGiaDung.Common;
using QuanLyDienGiaDung.Data;
using QuanLyDienGiaDung.Models;

namespace QuanLyDienGiaDung.Areas.Admin.Controllers;

public class SanPhamController : AdminControllerBase
{
    private const int KichThuocTrang = 15;
    private readonly ApplicationDbContext _db;

    public SanPhamController(ApplicationDbContext db)
    {
        _db = db;
    }

    // ------------------------------------------------------------------ DANH SÁCH
    public async Task<IActionResult> Index(string? q, int? maLoai, bool? trangThai, int trang = 1)
    {
        var query = _db.SanPham.AsNoTracking().AsQueryable();

        if (!string.IsNullOrWhiteSpace(q))
        {
            q = q.Trim();
            query = query.Where(p => p.TenSanPham.Contains(q) || p.MaSKU.Contains(q));
        }
        if (maLoai.HasValue) query = query.Where(p => p.MaLoai == maLoai.Value);
        if (trangThai.HasValue) query = query.Where(p => p.TrangThai == trangThai.Value);

        var tong = await query.CountAsync();
        var soTrang = Math.Max(1, (int)Math.Ceiling(tong / (double)KichThuocTrang));
        trang = Math.Clamp(trang, 1, soTrang);

        var items = await query
            .OrderByDescending(p => p.MaSanPham)
            .Skip((trang - 1) * KichThuocTrang)
            .Take(KichThuocTrang)
            .Select(p => new SanPhamListItem
            {
                MaSanPham = p.MaSanPham,
                MaSKU = p.MaSKU,
                TenSanPham = p.TenSanPham,
                TenLoai = p.Loai!.TenLoai,
                TenThuongHieu = p.ThuongHieu!.TenThuongHieu,
                GiaBan = p.GiaBan,
                GiaKhuyenMai = p.GiaKhuyenMai,
                SoLuongTon = p.SoLuongTon,
                NoiBat = p.NoiBat,
                TrangThai = p.TrangThai,
                AnhChinh = p.HinhAnh.Where(h => h.LaAnhChinh).Select(h => h.DuongDanAnh).FirstOrDefault()
            })
            .ToListAsync();

        var vm = new SanPhamListViewModel
        {
            KetQua = new PagedResult<SanPhamListItem>
            {
                Items = items, Page = trang, PageSize = KichThuocTrang, Total = tong
            },
            Q = q,
            MaLoai = maLoai,
            TrangThai = trangThai,
            DanhSachLoai = await LayDanhSachLoai()
        };
        foreach (var loai in vm.DanhSachLoai)
            loai.Selected = maLoai.HasValue && loai.Value == maLoai.Value.ToString();

        return View(vm);
    }

    // ------------------------------------------------------------------ THÊM
    [HttpGet]
    public async Task<IActionResult> Create()
    {
        var vm = new SanPhamFormViewModel();
        await NapDanhMuc(vm);
        return View("Form", vm);
    }

    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> Create(SanPhamFormViewModel vm)
    {
        await KiemTraNghiepVu(vm, null);
        if (!ModelState.IsValid)
        {
            await NapDanhMuc(vm);
            return View("Form", vm);
        }

        var sp = new SanPham { NgayTao = DateTime.Now, LuotXem = 0, SoLuongTon = vm.SoLuongTon };
        GanDuLieu(sp, vm);
        _db.SanPham.Add(sp);

        if (!await LuuAsync(vm))
        {
            await NapDanhMuc(vm);
            return View("Form", vm);
        }

        TempData["ThongBao"] = $"Đã thêm sản phẩm “{sp.TenSanPham}”.";
        return RedirectToAction(nameof(Index));
    }

    // ------------------------------------------------------------------ SỬA
    [HttpGet]
    public async Task<IActionResult> Edit(int id)
    {
        var sp = await _db.SanPham.AsNoTracking().FirstOrDefaultAsync(p => p.MaSanPham == id);
        if (sp == null) return NotFound();

        var vm = new SanPhamFormViewModel
        {
            MaSanPham = sp.MaSanPham,
            MaSKU = sp.MaSKU,
            TenSanPham = sp.TenSanPham,
            DuongDan = sp.DuongDan,
            MaLoai = sp.MaLoai,
            MaThuongHieu = sp.MaThuongHieu,
            GiaBan = sp.GiaBan,
            GiaKhuyenMai = sp.GiaKhuyenMai,
            SoLuongTon = sp.SoLuongTon,
            BaoHanhThang = sp.BaoHanhThang,
            XuatXu = sp.XuatXu,
            MoTaNgan = sp.MoTaNgan,
            MoTaChiTiet = sp.MoTaChiTiet,
            ThongSoKyThuat = sp.ThongSoKyThuat,
            NoiBat = sp.NoiBat,
            TrangThai = sp.TrangThai
        };
        await NapDanhMuc(vm);
        return View("Form", vm);
    }

    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> Edit(int id, SanPhamFormViewModel vm)
    {
        if (id != vm.MaSanPham) return BadRequest();

        var sp = await _db.SanPham.FirstOrDefaultAsync(p => p.MaSanPham == id);
        if (sp == null) return NotFound();

        await KiemTraNghiepVu(vm, id);
        if (!ModelState.IsValid)
        {
            vm.SoLuongTon = sp.SoLuongTon; // tồn kho không sửa tại đây, hiển thị lại giá trị thật
            await NapDanhMuc(vm);
            return View("Form", vm);
        }

        GanDuLieu(sp, vm);          // KHÔNG đụng SoLuongTon: tồn kho chỉ đổi qua nhập kho / đơn hàng
        sp.NgayCapNhat = DateTime.Now;

        if (!await LuuAsync(vm))
        {
            vm.SoLuongTon = sp.SoLuongTon;
            await NapDanhMuc(vm);
            return View("Form", vm);
        }

        TempData["ThongBao"] = $"Đã cập nhật sản phẩm “{sp.TenSanPham}”.";
        return RedirectToAction(nameof(Index));
    }

    // ------------------------------------------------------------------ BẬT/TẮT KINH DOANH (xóa mềm)
    // Không xóa cứng: sản phẩm đã nằm trong đơn hàng/phiếu nhập (khóa ngoại) và cần giữ lịch sử.
    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> DoiTrangThai(int id)
    {
        var sp = await _db.SanPham.FirstOrDefaultAsync(p => p.MaSanPham == id);
        if (sp == null) return NotFound();

        sp.TrangThai = !sp.TrangThai;
        sp.NgayCapNhat = DateTime.Now;
        await _db.SaveChangesAsync();

        TempData["ThongBao"] = sp.TrangThai
            ? $"Đã kinh doanh lại “{sp.TenSanPham}”."
            : $"Đã ngừng kinh doanh “{sp.TenSanPham}”.";
        return RedirectToAction(nameof(Index));
    }

    // ------------------------------------------------------------------ HỖ TRỢ
    private static void GanDuLieu(SanPham sp, SanPhamFormViewModel vm)
    {
        sp.MaSKU = vm.MaSKU;
        sp.TenSanPham = vm.TenSanPham.Trim();
        sp.DuongDan = vm.DuongDan!;
        sp.MaLoai = vm.MaLoai;
        sp.MaThuongHieu = vm.MaThuongHieu;
        sp.GiaBan = vm.GiaBan;
        sp.GiaKhuyenMai = vm.GiaKhuyenMai;
        sp.BaoHanhThang = vm.BaoHanhThang;
        sp.XuatXu = LamSach(vm.XuatXu);
        sp.MoTaNgan = LamSach(vm.MoTaNgan);
        sp.MoTaChiTiet = LamSach(vm.MoTaChiTiet);
        sp.ThongSoKyThuat = LamSach(vm.ThongSoKyThuat);
        sp.NoiBat = vm.NoiBat;
        sp.TrangThai = vm.TrangThai;
    }

    private static string? LamSach(string? s) => string.IsNullOrWhiteSpace(s) ? null : s.Trim();

    /// <summary>Lặp lại các UNIQUE/CHECK của database để báo lỗi tiếng Việt, đúng ô nhập.</summary>
    private async Task KiemTraNghiepVu(SanPhamFormViewModel vm, int? idDangSua)
    {
        vm.MaSKU = (vm.MaSKU ?? "").Trim();
        vm.DuongDan = string.IsNullOrWhiteSpace(vm.DuongDan)
            ? SlugHelper.Tao(vm.TenSanPham)
            : vm.DuongDan.Trim().ToLowerInvariant();

        // 0 hoặc để trống = không khuyến mãi (cột cho phép NULL, không cho phép 0)
        if (vm.GiaKhuyenMai is <= 0) vm.GiaKhuyenMai = null;

        if (vm.GiaKhuyenMai.HasValue && vm.GiaKhuyenMai.Value >= vm.GiaBan)
            ModelState.AddModelError(nameof(vm.GiaKhuyenMai), "Giá khuyến mãi phải nhỏ hơn giá bán.");

        if (!SlugHelper.HopLe.IsMatch(vm.DuongDan))
            ModelState.AddModelError(nameof(vm.DuongDan),
                "Đường dẫn chỉ gồm chữ thường không dấu, số và dấu gạch ngang (vd: tu-lanh-samsung-236l).");

        if (!string.IsNullOrWhiteSpace(vm.ThongSoKyThuat))
        {
            try { JsonDocument.Parse(vm.ThongSoKyThuat); }
            catch (JsonException)
            {
                ModelState.AddModelError(nameof(vm.ThongSoKyThuat),
                    "Thông số kỹ thuật phải là JSON hợp lệ, ví dụ: {\"Dung tích\":\"236 lít\"}");
            }
        }

        var id = idDangSua ?? 0;

        if (await _db.SanPham.AnyAsync(p => p.MaSKU == vm.MaSKU && p.MaSanPham != id))
            ModelState.AddModelError(nameof(vm.MaSKU), "Mã SKU này đã tồn tại.");

        if (await _db.SanPham.AnyAsync(p => p.DuongDan == vm.DuongDan && p.MaSanPham != id))
            ModelState.AddModelError(nameof(vm.DuongDan), "Đường dẫn này đã được sản phẩm khác sử dụng.");

        if (vm.MaLoai > 0 && !await _db.LoaiSanPham.AnyAsync(l => l.MaLoai == vm.MaLoai))
            ModelState.AddModelError(nameof(vm.MaLoai), "Loại sản phẩm không tồn tại.");

        if (vm.MaThuongHieu > 0 && !await _db.ThuongHieu.AnyAsync(t => t.MaThuongHieu == vm.MaThuongHieu))
            ModelState.AddModelError(nameof(vm.MaThuongHieu), "Thương hiệu không tồn tại.");
    }

    private async Task<bool> LuuAsync(SanPhamFormViewModel vm)
    {
        try
        {
            await _db.SaveChangesAsync();
            return true;
        }
        catch (DbUpdateException ex)
        {
            // Lỗi còn sót lại từ database (ví dụ hai người cùng lưu một SKU cùng lúc).
            ModelState.AddModelError(string.Empty,
                "Không lưu được dữ liệu: " + (ex.InnerException?.Message ?? ex.Message));
            return false;
        }
    }

    private async Task<List<SelectListItem>> LayDanhSachLoai() =>
        await _db.LoaiSanPham.AsNoTracking()
            .Where(l => l.TrangThai)
            .OrderBy(l => l.ThuTuHienThi).ThenBy(l => l.TenLoai)
            .Select(l => new SelectListItem { Value = l.MaLoai.ToString(), Text = l.TenLoai })
            .ToListAsync();

    private async Task NapDanhMuc(SanPhamFormViewModel vm)
    {
        vm.DanhSachLoai = await LayDanhSachLoai();
        vm.DanhSachThuongHieu = await _db.ThuongHieu.AsNoTracking()
            .Where(t => t.TrangThai)
            .OrderBy(t => t.TenThuongHieu)
            .Select(t => new SelectListItem { Value = t.MaThuongHieu.ToString(), Text = t.TenThuongHieu })
            .ToListAsync();
    }
}
