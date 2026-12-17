using System.Globalization;
using System.Text;
using System.Text.Json;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using QuanLyDienGiaDung.Data;
using QuanLyDienGiaDung.ViewModels;

namespace QuanLyDienGiaDung.Controllers;

public class SanPhamController : Controller
{
    private readonly ApplicationDbContext _context;

    public SanPhamController(ApplicationDbContext context)
    {
        _context = context;
    }

    public async Task<IActionResult> Index(string? q, int? maLoai)
    {
        var query = _context.SanPham
            .AsNoTracking()
            .Include(p => p.HinhAnh)
            .Include(p => p.Loai)
            .Include(p => p.ThuongHieu)
            .Where(p => p.TrangThai);

        if (maLoai.HasValue && maLoai.Value > 0)
        {
            query = query.Where(p => p.MaLoai == maLoai.Value);
            ViewBag.MaLoai = maLoai.Value;
        }

        var products = await query
            .OrderByDescending(p => p.NoiBat)
            .ThenBy(p => p.TenSanPham)
            .ToListAsync();

        if (!string.IsNullOrWhiteSpace(q))
        {
            var tuKhoaChuan = BoDauTiengViet(q.Trim());
            products = products
                .Where(p =>
                    BoDauTiengViet(p.TenSanPham).Contains(tuKhoaChuan, StringComparison.OrdinalIgnoreCase) ||
                    (!string.IsNullOrWhiteSpace(p.Loai?.TenLoai) &&
                     BoDauTiengViet(p.Loai.TenLoai).Contains(tuKhoaChuan, StringComparison.OrdinalIgnoreCase)) ||
                    (!string.IsNullOrWhiteSpace(p.ThuongHieu?.TenThuongHieu) &&
                     BoDauTiengViet(p.ThuongHieu.TenThuongHieu).Contains(tuKhoaChuan, StringComparison.OrdinalIgnoreCase)))
                .ToList();

            ViewBag.Keyword = q.Trim();
        }

        ViewBag.DanhSachLoai = await _context.LoaiSanPham
            .AsNoTracking()
            .ToListAsync();

        return View(products);
    }

    // GET /SanPham/Details/47
    public async Task<IActionResult> Details(int id)
    {
        var sp = await _context.SanPham
            .AsNoTracking()
            .Include(p => p.Loai)
            .Include(p => p.ThuongHieu)
            .Include(p => p.HinhAnh)
            .FirstOrDefaultAsync(p => p.MaSanPham == id && p.TrangThai);

        if (sp == null) return NotFound();

        await _context.SanPham
            .Where(p => p.MaSanPham == id)
            .ExecuteUpdateAsync(s => s.SetProperty(p => p.LuotXem, p => p.LuotXem + 1));

        var vm = new SanPhamDetailsViewModel
        {
            SanPham = sp,
            DanhSachAnh = sp.HinhAnh
                .OrderByDescending(h => h.LaAnhChinh).ThenBy(h => h.ThuTu)
                .Select(h => h.DuongDanAnh)
                .ToList(),
            ThongSo = DocThongSo(sp.ThongSoKyThuat)
        };
        return View(vm);
    }

    private static string BoDauTiengViet(string input)
    {
        if (string.IsNullOrEmpty(input)) return string.Empty;

        var normalized = input
            .Replace('đ', 'd')
            .Replace('Đ', 'D')
            .Normalize(NormalizationForm.FormD);

        var sb = new StringBuilder(normalized.Length);
        foreach (var ch in normalized)
        {
            var category = CharUnicodeInfo.GetUnicodeCategory(ch);
            if (category != UnicodeCategory.NonSpacingMark)
            {
                sb.Append(ch);
            }
        }

        return sb.ToString().Normalize(NormalizationForm.FormC);
    }

    /// <summary>Cột ThongSoKyThuat là chuỗi JSON dạng {"Dung tích":"236 lít", ...}.</summary>
    private static Dictionary<string, string> DocThongSo(string? json)
    {
        var kq = new Dictionary<string, string>();
        if (string.IsNullOrWhiteSpace(json)) return kq;

        try
        {
            using var doc = JsonDocument.Parse(json);
            if (doc.RootElement.ValueKind != JsonValueKind.Object) return kq;

            foreach (var prop in doc.RootElement.EnumerateObject())
                kq[prop.Name] = prop.Value.ToString();
        }
        catch (JsonException)
        {
        }
        return kq;
    }
}