using System.ComponentModel.DataAnnotations;

namespace QuanLyDienGiaDung.Areas.Admin.Models;

/// <summary>Một dòng trong danh sách phiếu nhập.</summary>
public class PhieuNhapItem
{
    public int MaPhieuNhap { get; set; }
    public string SoPhieuNhap { get; set; } = "";
    public DateTime NgayNhap { get; set; }
    public string TenNhaCungCap { get; set; } = "";
    public string NguoiLap { get; set; } = "";
    public int SoMatHang { get; set; }
    public int TongSoLuong { get; set; }
    public decimal TongTien { get; set; }
    public string? GhiChu { get; set; }
}

public class PhieuNhapListViewModel
{
    public List<PhieuNhapItem> DanhSach { get; set; } = new();
    public int? MaNhaCungCap { get; set; }
    public List<LuaChon> NhaCungCap { get; set; } = new();
}

/// <summary>Một dòng hàng trong phiếu nhập (dùng cho form và trang chi tiết).</summary>
public class DongNhapKho
{
    public int MaSanPham { get; set; }
    public string? TenSanPham { get; set; }
    public string? MaSKU { get; set; }

    [Range(1, 100000, ErrorMessage = "Số lượng phải từ 1 đến 100.000.")]
    public int SoLuong { get; set; } = 1;

    [Range(1, 1000000000, ErrorMessage = "Giá nhập phải lớn hơn 0.")]
    public decimal GiaNhap { get; set; }

    public decimal ThanhTien => SoLuong * GiaNhap;
    public int? TonSauNhap { get; set; }
}

/// <summary>Form lập phiếu nhập: đầu phiếu + nhiều dòng hàng.</summary>
public class PhieuNhapFormViewModel
{
    [Required(ErrorMessage = "Vui lòng chọn nhà cung cấp.")]
    [Display(Name = "Nhà cung cấp")]
    public int? MaNhaCungCap { get; set; }

    [StringLength(500, ErrorMessage = "Ghi chú tối đa 500 ký tự.")]
    [Display(Name = "Ghi chú")]
    public string? GhiChu { get; set; }

    public List<DongNhapKho> Dong { get; set; } = new();

    // Dữ liệu cho dropdown
    public List<LuaChon> NhaCungCap { get; set; } = new();
    public List<SanPhamLuaChon> SanPham { get; set; } = new();
}

public class LuaChon
{
    public int Ma { get; set; }
    public string Ten { get; set; } = "";
}

public class SanPhamLuaChon
{
    public int MaSanPham { get; set; }
    public string TenSanPham { get; set; } = "";
    public string MaSKU { get; set; } = "";
    public int SoLuongTon { get; set; }
    /// <summary>Giá nhập gần nhất (gợi ý điền sẵn); 0 nếu chưa nhập lần nào.</summary>
    public decimal GiaNhapGanNhat { get; set; }
}

public class PhieuNhapDetailsViewModel
{
    public PhieuNhapItem Phieu { get; set; } = new();
    public string? NguoiLienHe { get; set; }
    public string? SoDienThoaiNcc { get; set; }
    public List<DongNhapKho> Dong { get; set; } = new();
}
