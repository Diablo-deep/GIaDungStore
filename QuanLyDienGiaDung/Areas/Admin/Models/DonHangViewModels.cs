using QuanLyDienGiaDung.Common;
using QuanLyDienGiaDung.Models;

namespace QuanLyDienGiaDung.Areas.Admin.Models;

public class DonHangListItem
{
    public int MaDonHang { get; set; }
    public string SoDonHang { get; set; } = "";
    public string TenNguoiNhan { get; set; } = "";
    public string SoDienThoaiNhan { get; set; } = "";
    public DateTime NgayDat { get; set; }
    public decimal TongThanhToan { get; set; }
    public string PhuongThucThanhToan { get; set; } = "";
    public string TrangThaiThanhToan { get; set; } = "";
    public string TrangThai { get; set; } = "";
}

public class DonHangListViewModel
{
    public PagedResult<DonHangListItem> KetQua { get; set; } = new();
    public string? Q { get; set; }
    public string? TrangThai { get; set; }
    public string SapXep { get; set; } = "ngay_moi";
    public Dictionary<string, int> SoDonTheoTrangThai { get; set; } = new();
    public int TongSoDon => SoDonTheoTrangThai.Values.Sum();
}

public class DonHangSanPhamItem
{
    public int MaSanPham { get; set; }
    public string TenSanPham { get; set; } = "";
    public string MaSKU { get; set; } = "";
    public int SoLuong { get; set; }
    public decimal DonGia { get; set; }
    public decimal ThanhTien { get; set; }
    public string Anh { get; set; } = "/images/no-image.jpg";
}

public class DonHangLichSuItem
{
    public string? TrangThaiCu { get; set; }
    public string TrangThaiMoi { get; set; } = "";
    public string NguoiThucHien { get; set; } = "Hệ thống";
    public string? GhiChu { get; set; }
    public DateTime ThoiGian { get; set; }
}

public class DonHangDetailsViewModel
{
    public DonHang Don { get; set; } = null!;
    public string TenKhach { get; set; } = "";
    public string EmailKhach { get; set; } = "";
    public List<DonHangSanPhamItem> SanPham { get; set; } = new();
    public List<DonHangLichSuItem> LichSu { get; set; } = new();
}

/// <summary>Tên hiển thị cho phương thức / trạng thái thanh toán (khớp CK_DonHang_PTTT, CK_DonHang_TTTT).</summary>
public static class ThanhToanText
{
    public static string PhuongThuc(string ma) => ma switch
    {
        "COD" => "Thanh toán khi nhận hàng (COD)",
        "ChuyenKhoan" => "Chuyển khoản",
        "VNPay" => "VNPay",
        "MoMo" => "MoMo",
        _ => ma
    };

    public static string TrangThai(string ma) => ma switch
    {
        "ChuaThanhToan" => "Chưa thanh toán",
        "DaThanhToan" => "Đã thanh toán",
        "DaHoanTien" => "Đã hoàn tiền",
        _ => ma
    };

    public static string Badge(string ma) => ma switch
    {
        "DaThanhToan" => "bg-success",
        "DaHoanTien" => "bg-secondary",
        _ => "bg-warning text-dark"
    };
}

/// <summary>Bước xử lý tiếp theo của một đơn (theo luồng của sp_CapNhatTrangThaiDonHang).</summary>
public static class BuocTiepTheo
{
    public static (string Ma, string Nhan, string Btn, string XacNhan)? Cua(string trangThai) => trangThai switch
    {
        TrangThaiDon.ChoXacNhan => (TrangThaiDon.DaXacNhan, "Xác nhận đơn", "btn-success", "Xác nhận đơn hàng này?"),
        TrangThaiDon.DaXacNhan => (TrangThaiDon.DangGiao, "Giao hàng", "btn-primary", "Chuyển đơn sang trạng thái đang giao?"),
        TrangThaiDon.DangGiao => (TrangThaiDon.DaGiao, "Đã giao thành công", "btn-success", "Xác nhận khách đã nhận hàng? Đơn COD sẽ được ghi nhận đã thanh toán."),
        _ => null
    };

    public static bool CoTheHuy(string trangThai) =>
        trangThai is TrangThaiDon.ChoXacNhan or TrangThaiDon.DaXacNhan or TrangThaiDon.DangGiao;
}
