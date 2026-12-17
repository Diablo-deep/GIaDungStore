namespace QuanLyDienGiaDung.ViewModels;

public class GioHangItem
{
    public int MaSanPham { get; set; }
    public string TenSanPham { get; set; } = "";
    public string? AnhChinh { get; set; }
    public decimal DonGia { get; set; }
    public int SoLuong { get; set; }
    public int SoLuongTon { get; set; }
    public bool ConBan { get; set; }

    public decimal ThanhTien => DonGia * SoLuong;
    /// <summary>true nếu đặt hàng sẽ thất bại vì sản phẩm ngừng bán hoặc không đủ hàng.</summary>
    public bool CoVanDe => !ConBan || SoLuong > SoLuongTon;
}

public class GioHangViewModel
{
    public List<GioHangItem> Items { get; set; } = new();
    public decimal TamTinh => Items.Sum(i => i.ThanhTien);
    public bool CoVanDe => Items.Any(i => i.CoVanDe);
}
