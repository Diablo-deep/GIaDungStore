using System.ComponentModel.DataAnnotations;
namespace QuanLyDienGiaDung.ViewModels;
public class CapNhatTaiKhoanViewModel
{
    [Required, StringLength(100)] public string HoTen { get; set; } = "";
    [Required, EmailAddress, StringLength(100)] public string Email { get; set; } = "";
    [Required, RegularExpression("^0[1-9][0-9]{8}$", ErrorMessage="Số điện thoại phải gồm 10 chữ số hợp lệ.")] public string SoDienThoai { get; set; } = "";
    public string? GioiTinh { get; set; }
    [DataType(DataType.Date)] public DateTime? NgaySinh { get; set; }
}
public class DoiMatKhauViewModel
{
    [Required, DataType(DataType.Password)] public string MatKhauHienTai { get; set; } = "";
    [Required, MinLength(8), DataType(DataType.Password)] public string MatKhauMoi { get; set; } = "";
    [Required, Compare(nameof(MatKhauMoi)), DataType(DataType.Password)] public string XacNhanMatKhau { get; set; } = "";
}
public class DonHangSanPhamViewModel { public int MaSanPham {get;set;} public string TenSanPham {get;set;}=""; public int SoLuong {get;set;} public decimal DonGia {get;set;} public decimal ThanhTien {get;set;} public string Anh {get;set;}=""; }
public class LichSuDonHangViewModel { public string TrangThai {get;set;}=""; public string GhiChu {get;set;}=""; public DateTime ThoiGian {get;set;} }
