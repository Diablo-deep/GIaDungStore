namespace QuanLyDienGiaDung.Common;

/// <summary>Tên vai trò - trùng khớp cột VaiTro.TenVaiTro trong database.</summary>
public static class Roles
{
    public const string QuanTriVien = "QuanTriVien";
    public const string NhanVien = "NhanVien";
    public const string KhachHang = "KhachHang";

    /// <summary>Dùng cho [Authorize(Roles = ...)] của khu vực Admin.</summary>
    public const string QuanTriVaNhanVien = QuanTriVien + "," + NhanVien;
}
