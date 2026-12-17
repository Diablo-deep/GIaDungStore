using System.ComponentModel.DataAnnotations;
using Microsoft.AspNetCore.Mvc.ModelBinding.Validation;
using Microsoft.AspNetCore.Mvc.Rendering;
using QuanLyDienGiaDung.Common;

namespace QuanLyDienGiaDung.Areas.Admin.Models;

public class SanPhamListItem
{
    public int MaSanPham { get; set; }
    public string MaSKU { get; set; } = "";
    public string TenSanPham { get; set; } = "";
    public string TenLoai { get; set; } = "";
    public string TenThuongHieu { get; set; } = "";
    public decimal GiaBan { get; set; }
    public decimal? GiaKhuyenMai { get; set; }
    public int SoLuongTon { get; set; }
    public bool NoiBat { get; set; }
    public bool TrangThai { get; set; }
    public string? AnhChinh { get; set; }
}

public class SanPhamListViewModel
{
    public PagedResult<SanPhamListItem> KetQua { get; set; } = new();
    public string? Q { get; set; }
    public int? MaLoai { get; set; }
    public bool? TrangThai { get; set; }
    public List<SelectListItem> DanhSachLoai { get; set; } = new();
}

/// <summary>Form thêm/sửa sản phẩm. Các ràng buộc lặp lại các CHECK của database để báo lỗi thân thiện thay vì lỗi SQL.</summary>
public class SanPhamFormViewModel
{
    public int MaSanPham { get; set; }
    public bool IsEdit => MaSanPham > 0;

    [Display(Name = "Mã SKU / model")]
    [Required(ErrorMessage = "Vui lòng nhập mã SKU.")]
    [StringLength(50, ErrorMessage = "Mã SKU tối đa 50 ký tự.")]
    public string MaSKU { get; set; } = "";

    [Display(Name = "Tên sản phẩm")]
    [Required(ErrorMessage = "Vui lòng nhập tên sản phẩm.")]
    [StringLength(200, ErrorMessage = "Tên sản phẩm tối đa 200 ký tự.")]
    public string TenSanPham { get; set; } = "";

    [Display(Name = "Đường dẫn (slug)")]
    [StringLength(220, ErrorMessage = "Đường dẫn tối đa 220 ký tự.")]
    public string? DuongDan { get; set; }

    [Display(Name = "Loại sản phẩm")]
    [Range(1, int.MaxValue, ErrorMessage = "Vui lòng chọn loại sản phẩm.")]
    public int MaLoai { get; set; }

    [Display(Name = "Thương hiệu")]
    [Range(1, int.MaxValue, ErrorMessage = "Vui lòng chọn thương hiệu.")]
    public int MaThuongHieu { get; set; }

    [Display(Name = "Giá bán (đ)")]
    [Range(1, 100000000000, ErrorMessage = "Giá bán phải lớn hơn 0.")]
    public decimal GiaBan { get; set; }

    [Display(Name = "Giá khuyến mãi (đ)")]
    [Range(0, 100000000000, ErrorMessage = "Giá khuyến mãi không hợp lệ.")]
    public decimal? GiaKhuyenMai { get; set; }

    [Display(Name = "Tồn kho ban đầu")]
    [Range(0, 1000000, ErrorMessage = "Số lượng tồn phải từ 0 trở lên.")]
    public int SoLuongTon { get; set; }

    [Display(Name = "Bảo hành (tháng)")]
    [Range(0, 120, ErrorMessage = "Bảo hành từ 0 đến 120 tháng.")]
    public int BaoHanhThang { get; set; } = 12;

    [Display(Name = "Xuất xứ")]
    [StringLength(50)]
    public string? XuatXu { get; set; }

    [Display(Name = "Mô tả ngắn")]
    [StringLength(500, ErrorMessage = "Mô tả ngắn tối đa 500 ký tự.")]
    public string? MoTaNgan { get; set; }

    [Display(Name = "Mô tả chi tiết")]
    public string? MoTaChiTiet { get; set; }

    [Display(Name = "Thông số kỹ thuật (JSON)")]
    public string? ThongSoKyThuat { get; set; }

    [Display(Name = "Sản phẩm nổi bật")]
    public bool NoiBat { get; set; }

    [Display(Name = "Đang kinh doanh")]
    public bool TrangThai { get; set; } = true;

    [ValidateNever] public List<SelectListItem> DanhSachLoai { get; set; } = new();
    [ValidateNever] public List<SelectListItem> DanhSachThuongHieu { get; set; } = new();
}
