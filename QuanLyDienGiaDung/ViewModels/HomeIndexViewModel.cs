using QuanLyDienGiaDung.Models;

namespace QuanLyDienGiaDung.ViewModels;

public class HomeIndexViewModel
{
    public IReadOnlyList<LoaiSanPham> DanhMuc { get; set; } = Array.Empty<LoaiSanPham>();
    public IReadOnlyList<SanPham> SanPhamNoiBat { get; set; } = Array.Empty<SanPham>();
}
