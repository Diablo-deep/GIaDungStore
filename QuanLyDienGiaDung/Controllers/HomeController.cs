using System.Diagnostics;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using QuanLyDienGiaDung.Data;
using QuanLyDienGiaDung.Models;
using QuanLyDienGiaDung.ViewModels;

namespace QuanLyDienGiaDung.Controllers
{
    public class HomeController : Controller
    {
        private readonly ILogger<HomeController> _logger;
        private readonly ApplicationDbContext _context;

        public HomeController(ILogger<HomeController> logger, ApplicationDbContext context)
        {
            _logger = logger;
            _context = context;
        }

        public async Task<IActionResult> Index()
        {
            var vm = new HomeIndexViewModel
            {
                DanhMuc = await _context.LoaiSanPham.AsNoTracking()
                    .Where(x => x.TrangThai)
                    .OrderBy(x => x.ThuTuHienThi)
                    .Take(8)
                    .ToListAsync(),
                SanPhamNoiBat = await _context.SanPham.AsNoTracking()
                    .Where(x => x.TrangThai)
                    .Include(x => x.HinhAnh)
                    .OrderByDescending(x => x.NoiBat)
                    .ThenByDescending(x => x.LuotXem)
                    .Take(8)
                    .ToListAsync()
            };

            return View(vm);
        }

        public IActionResult Privacy() => View();

        [ResponseCache(Duration = 0, Location = ResponseCacheLocation.None, NoStore = true)]
        public IActionResult Error()
        {
            return View(new ErrorViewModel { RequestId = Activity.Current?.Id ?? HttpContext.TraceIdentifier });
        }
    }
}
