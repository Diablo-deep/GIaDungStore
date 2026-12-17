using QuanLyDienGiaDung.Models;

namespace QuanLyDienGiaDung.ViewModels;

public class SanPhamDetailsViewModel
{
    public SanPham SanPham { get; set; } = null!;
    public List<string> DanhSachAnh { get; set; } = new();
    public Dictionary<string, string> ThongSo { get; set; } = new();

    public decimal GiaHienTai =>
        SanPham.GiaKhuyenMai.HasValue && SanPham.GiaKhuyenMai.Value > 0
            ? SanPham.GiaKhuyenMai.Value
            : SanPham.GiaBan;

    public bool DangKhuyenMai => GiaHienTai < SanPham.GiaBan;
}
