using System.ComponentModel.DataAnnotations;
using System.ComponentModel.DataAnnotations.Schema;

namespace QuanLyDienGiaDung.Models;

[Table("VaiTro")]
public class VaiTro
{
    [Key, DatabaseGenerated(DatabaseGeneratedOption.None)]
    public int MaVaiTro { get; set; }

    [Required, StringLength(30)]
    public string TenVaiTro { get; set; } = "";

    [Required, StringLength(50)]
    public string TenHienThi { get; set; } = "";

    [StringLength(255)]
    public string? MoTa { get; set; }
}
