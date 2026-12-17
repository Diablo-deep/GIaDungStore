using System.ComponentModel.DataAnnotations;
using System.ComponentModel.DataAnnotations.Schema;

namespace QuanLyDienGiaDung.Models;

[Table("TaiKhoan")]
public class TaiKhoan
{
    [Key]
    public int MaTaiKhoan { get; set; }

    [Required, StringLength(50)]
    public string TenDangNhap { get; set; } = "";

    [Required, StringLength(100)]
    public string Email { get; set; } = "";

    [Required, StringLength(256)]
    public string MatKhauHash { get; set; } = "";

    [Required, StringLength(100)]
    public string HoTen { get; set; } = "";

    [Required, StringLength(10)]
    public string SoDienThoai { get; set; } = "";

    [StringLength(10)]
    public string? GioiTinh { get; set; }

    [Column(TypeName = "date")]
    public DateTime? NgaySinh { get; set; }

    [StringLength(255)]
    public string? AnhDaiDien { get; set; }

    public int MaVaiTro { get; set; }

    [ForeignKey(nameof(MaVaiTro))]
    public VaiTro? VaiTro { get; set; }

    public bool TrangThai { get; set; }
    public DateTime NgayTao { get; set; }
    public DateTime? LanDangNhapCuoi { get; set; }
}
