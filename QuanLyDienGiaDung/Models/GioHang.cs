using System.ComponentModel.DataAnnotations;
using System.ComponentModel.DataAnnotations.Schema;

namespace QuanLyDienGiaDung.Models;

[Table("GioHang")]
public class GioHang
{
    [Key]
    public int MaGioHang { get; set; }

    public int MaTaiKhoan { get; set; }
    public int MaSanPham { get; set; }
    public int SoLuong { get; set; }
    public DateTime NgayThem { get; set; }

    [ForeignKey(nameof(MaSanPham))]
    public SanPham? SanPham { get; set; }
}
