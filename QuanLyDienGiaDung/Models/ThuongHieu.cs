using System.ComponentModel.DataAnnotations;
using System.ComponentModel.DataAnnotations.Schema;

namespace QuanLyDienGiaDung.Models;

[Table("ThuongHieu")]
public class ThuongHieu
{
    [Key]
    public int MaThuongHieu { get; set; }

    [Required, StringLength(100)]
    public string TenThuongHieu { get; set; } = "";

    [Required, StringLength(120)]
    public string DuongDan { get; set; } = "";

    [StringLength(50)]
    public string? QuocGia { get; set; }

    [StringLength(255)]
    public string? Logo { get; set; }

    [StringLength(500)]
    public string? MoTa { get; set; }

    public bool TrangThai { get; set; }
}
