using System.ComponentModel.DataAnnotations;
using System.ComponentModel.DataAnnotations.Schema;

namespace QuanLyDienGiaDung.Models;

[Table("SanPham")]
public class SanPham
{
    [Key]
    public int MaSanPham { get; set; }

    [Required, StringLength(50)]
    public string MaSKU { get; set; } = "";

    [Required, StringLength(200)]
    public string TenSanPham { get; set; } = "";

    [Required, StringLength(220)]
    public string DuongDan { get; set; } = "";

    public int MaLoai { get; set; }
    public int MaThuongHieu { get; set; }

    [Column(TypeName = "decimal(18,0)")]
    public decimal GiaBan { get; set; }

    [Column(TypeName = "decimal(18,0)")]
    public decimal? GiaKhuyenMai { get; set; }

    /// <summary>Chỉ thay đổi qua nghiệp vụ: nhập kho (+), đặt hàng (-), hủy đơn (+).</summary>
    public int SoLuongTon { get; set; }

    public int BaoHanhThang { get; set; }

    [StringLength(50)]
    public string? XuatXu { get; set; }

    [StringLength(500)]
    public string? MoTaNgan { get; set; }

    public string? MoTaChiTiet { get; set; }

    /// <summary>Chuỗi JSON hợp lệ (DB có CHECK ISJSON).</summary>
    public string? ThongSoKyThuat { get; set; }

    public int LuotXem { get; set; }
    public bool NoiBat { get; set; }

    /// <summary>true = đang kinh doanh; false = ngừng kinh doanh (xóa mềm).</summary>
    public bool TrangThai { get; set; }

    public DateTime NgayTao { get; set; }
    public DateTime? NgayCapNhat { get; set; }

    [ForeignKey(nameof(MaLoai))]
    public LoaiSanPham? Loai { get; set; }

    [ForeignKey(nameof(MaThuongHieu))]
    public ThuongHieu? ThuongHieu { get; set; }

    public ICollection<HinhAnhSanPham> HinhAnh { get; set; } = new List<HinhAnhSanPham>();
}
