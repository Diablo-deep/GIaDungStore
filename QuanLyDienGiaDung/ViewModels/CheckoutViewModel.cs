using System.ComponentModel.DataAnnotations;

namespace QuanLyDienGiaDung.ViewModels;

public class CheckoutViewModel
{
    [Required, StringLength(100), Display(Name = "Người nhận")]
    public string TenNguoiNhan { get; set; } = "";
    [Required, RegularExpression(@"^0[1-9][0-9]{8}$", ErrorMessage = "Số điện thoại phải gồm 10 chữ số.")]
    [Display(Name = "Số điện thoại")]
    public string SoDienThoai { get; set; } = "";
    [Required, StringLength(200), Display(Name = "Địa chỉ cụ thể")]
    public string DiaChiChiTiet { get; set; } = "";
    [Required, StringLength(100), Display(Name = "Phường/Xã")]
    public string PhuongXa { get; set; } = "";
    [Required, StringLength(100), Display(Name = "Tỉnh/Thành phố")]
    public string TinhThanh { get; set; } = "";
    [Required, StringLength(20), Display(Name = "Thanh toán")]
    public string PhuongThucThanhToan { get; set; } = "COD";
    [StringLength(30), Display(Name = "Mã giảm giá")]
    public string? MaCodeKhuyenMai { get; set; }
    [StringLength(500), Display(Name = "Ghi chú")]
    public string? GhiChu { get; set; }
}
