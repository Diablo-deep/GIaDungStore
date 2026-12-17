using System.ComponentModel.DataAnnotations;

namespace QuanLyDienGiaDung.ViewModels;

public class LoginViewModel
{
    [Display(Name = "Tên đăng nhập hoặc email")]
    [Required(ErrorMessage = "Vui lòng nhập tên đăng nhập hoặc email.")]
    public string TenDangNhap { get; set; } = "";

    [Display(Name = "Mật khẩu")]
    [Required(ErrorMessage = "Vui lòng nhập mật khẩu.")]
    [DataType(DataType.Password)]
    public string MatKhau { get; set; } = "";

    [Display(Name = "Ghi nhớ đăng nhập")]
    public bool GhiNho { get; set; }

    public string? ReturnUrl { get; set; }
}
