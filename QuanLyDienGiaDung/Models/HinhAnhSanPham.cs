using System.ComponentModel.DataAnnotations;
using System.ComponentModel.DataAnnotations.Schema;

namespace QuanLyDienGiaDung.Models;

[Table("HinhAnhSanPham")]
public class HinhAnhSanPham
{
    [Key]
    public int MaHinhAnh { get; set; }

    public int MaSanPham { get; set; }

    [Required, StringLength(255)]
    public string DuongDanAnh { get; set; } = "";

    public int ThuTu { get; set; }
    public bool LaAnhChinh { get; set; }
}
