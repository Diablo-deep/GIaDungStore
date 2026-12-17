using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using QuanLyDienGiaDung.Common;

namespace QuanLyDienGiaDung.Areas.Admin.Controllers;

/// <summary>
/// Mọi controller trong khu vực Admin kế thừa lớp này => mặc định chỉ QuanTriVien và NhanVien được vào.
/// Chức năng chỉ dành cho quản trị viên (tài khoản, phân quyền...) sẽ thêm [Authorize(Roles = Roles.QuanTriVien)] riêng.
/// </summary>
[Area("Admin")]
[Authorize(Roles = Roles.QuanTriVaNhanVien)]
public abstract class AdminControllerBase : Controller
{
}
