namespace QuanLyDienGiaDung.Areas.Admin.Models;

public record ThongKeThang(int Thang, int SoDon, decimal DoanhThu);

public class DonGanDayItem
{
    public int MaDonHang { get; set; }
    public string SoDonHang { get; set; } = "";
    public string TenNguoiNhan { get; set; } = "";
    public DateTime NgayDat { get; set; }
    public decimal TongThanhToan { get; set; }
    public string TrangThai { get; set; } = "";
}

public class SapHetHangItem
{
    public int MaSanPham { get; set; }
    public string TenSanPham { get; set; } = "";
    public string MaSKU { get; set; } = "";
    public int SoLuongTon { get; set; }
}

public class DashboardViewModel
{
    public const int NguongSapHet = 5;

    public int Nam { get; set; }
    public int TongSanPhamDangBan { get; set; }
    public int SapHetHang { get; set; }
    public int HetHang { get; set; }
    public int DonChoXacNhan { get; set; }
    public decimal DoanhThuThangNay { get; set; }

    public Dictionary<string, int> DonTheoTrangThai { get; set; } = new();
    public List<ThongKeThang> DoanhThuTheoThang { get; set; } = new();
    public List<DonGanDayItem> DonMoiNhat { get; set; } = new();
    public List<SapHetHangItem> SanPhamSapHet { get; set; } = new();

    public decimal TongDoanhThuNam => DoanhThuTheoThang.Sum(t => t.DoanhThu);
}
