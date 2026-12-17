using System.ComponentModel.DataAnnotations;

namespace QuanLyDienGiaDung.ViewModels;

public class RegisterViewModel
{
    [Required, StringLength(50, MinimumLength = 4), RegularExpression(@"^[^\s]+$", ErrorMessage = "Tên đăng nhập không được chứa khoảng trắng.")]
    [Display(Name = "Tên đăng nhập")]
    public string TenDangNhap { get; set; } = "";

    [Required, EmailAddress, StringLength(100)]
    [Display(Name = "Email")]
    public string Email { get; set; } = "";

    [Required, StringLength(100, MinimumLength = 2)]
    [Display(Name = "Họ và tên")]
    public string HoTen { get; set; } = "";

    [Required, RegularExpression(@"^0[1-9][0-9]{8}$", ErrorMessage = "Số điện thoại phải gồm 10 chữ số và bắt đầu bằng 0.")]
    [Display(Name = "Số điện thoại")]
    public string SoDienThoai { get; set; } = "";

    [Required, StringLength(100, MinimumLength = 8), DataType(DataType.Password)]
    [Display(Name = "Mật khẩu")]
    public string MatKhau { get; set; } = "";

    [Required, Compare(nameof(MatKhau), ErrorMessage = "Mật khẩu xác nhận không khớp."), DataType(DataType.Password)]
    [Display(Name = "Xác nhận mật khẩu")]
    public string XacNhanMatKhau { get; set; } = "";
}
