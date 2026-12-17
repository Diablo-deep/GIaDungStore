using System.ComponentModel.DataAnnotations;
using System.ComponentModel.DataAnnotations.Schema;

namespace QuanLyDienGiaDung.Models;

[Table("LoaiSanPham")]
public class LoaiSanPham
{
    [Key]
    public int MaLoai { get; set; }

    [Required, StringLength(100)]
    public string TenLoai { get; set; } = "";

    [Required, StringLength(120)]
    public string DuongDan { get; set; } = "";

    [StringLength(500)]
    public string? MoTa { get; set; }

    [StringLength(255)]
    public string? HinhAnh { get; set; }

    public int ThuTuHienThi { get; set; }
    public bool TrangThai { get; set; }
}
