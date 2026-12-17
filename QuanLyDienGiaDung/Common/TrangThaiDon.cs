namespace QuanLyDienGiaDung.Common;

/// <summary>Mã trạng thái đơn hàng (khớp CK_DonHang_TrangThai) + tên hiển thị + màu badge Bootstrap.</summary>
public static class TrangThaiDon
{
    public const string ChoXacNhan = "ChoXacNhan";
    public const string DaXacNhan = "DaXacNhan";
    public const string DangGiao = "DangGiao";
    public const string DaGiao = "DaGiao";
    public const string DaHuy = "DaHuy";

    public static readonly string[] TatCa = { ChoXacNhan, DaXacNhan, DangGiao, DaGiao, DaHuy };

    public static string Ten(string ma) => ma switch
    {
        ChoXacNhan => "Chờ xác nhận",
        DaXacNhan => "Đã xác nhận",
        DangGiao => "Đang giao",
        DaGiao => "Đã giao",
        DaHuy => "Đã hủy",
        _ => ma
    };

    public static string Badge(string ma) => ma switch
    {
        ChoXacNhan => "bg-warning text-dark",
        DaXacNhan => "bg-info text-dark",
        DangGiao => "bg-primary",
        DaGiao => "bg-success",
        DaHuy => "bg-secondary",
        _ => "bg-light text-dark"
    };
}
