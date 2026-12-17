using System.ComponentModel.DataAnnotations;
using System.ComponentModel.DataAnnotations.Schema;

namespace QuanLyDienGiaDung.Models;

/// <summary>
/// Đơn hàng. Giai đoạn 1 chỉ cần đọc (dashboard). Việc ĐỔI TRẠNG THÁI phải đi qua
/// stored procedure sp_CapNhatTrangThaiDonHang để đảm bảo hoàn kho, hoàn lượt mã giảm giá, ghi lịch sử.
/// </summary>
[Table("DonHang")]
public class DonHang
{
    [Key]
    public int MaDonHang { get; set; }

    [DatabaseGenerated(DatabaseGeneratedOption.Computed)]
    public string SoDonHang { get; private set; } = "";

    public int MaTaiKhoan { get; set; }

    [ForeignKey(nameof(MaTaiKhoan))]
    public TaiKhoan? TaiKhoan { get; set; }

    public int? MaKhuyenMai { get; set; }

    [Required, StringLength(100)]
    public string TenNguoiNhan { get; set; } = "";

    [Required, StringLength(10)]
    public string SoDienThoaiNhan { get; set; } = "";

    [Required, StringLength(400)]
    public string DiaChiGiaoHang { get; set; } = "";

    public DateTime NgayDat { get; set; }

    [Column(TypeName = "decimal(18,0)")]
    public decimal TongTienHang { get; set; }

    [Column(TypeName = "decimal(18,0)")]
    public decimal PhiVanChuyen { get; set; }

    [Column(TypeName = "decimal(18,0)")]
    public decimal TienGiam { get; set; }

    [DatabaseGenerated(DatabaseGeneratedOption.Computed)]
    [Column(TypeName = "decimal(18,0)")]
    public decimal TongThanhToan { get; private set; }

    [Required, StringLength(20)]
    public string PhuongThucThanhToan { get; set; } = "COD";

    [Required, StringLength(20)]
    public string TrangThaiThanhToan { get; set; } = "ChuaThanhToan";

    [Required, StringLength(20)]
    public string TrangThai { get; set; } = "ChoXacNhan";

    [StringLength(500)]
    public string? GhiChu { get; set; }

    [StringLength(500)]
    public string? LyDoHuy { get; set; }

    public DateTime? NgayCapNhat { get; set; }
}
