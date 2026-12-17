# Bộ ảnh website quản lý điện gia dụng

Bộ ảnh gồm 279 file, khớp 100% với 275 đường dẫn ảnh trong database `QuanLyDienGiaDung` (file `01_TaoDatabase_DuLieuMau.sql`). Ngoài ra có thêm 3 banner trang chủ và 1 ảnh dự phòng.

## 1. Cài vào project

1. Giải nén file zip ngay tại **thư mục gốc của project ASP.NET Core** (thư mục chứa file `.csproj`). Thư mục `wwwroot` trong zip sẽ nhập vào `wwwroot` có sẵn của project.
2. Kiểm tra `Program.cs` có dòng `app.UseStaticFiles();`.
3. Chạy web, mở thử `https://localhost:<port>/images/no-image.jpg`.

## 2. Chia sẻ cho cả nhóm qua Git

Nếu mọi người không thấy ảnh thường là vì thư mục ảnh chưa được đưa lên Git. Sau khi giải nén, làm các bước sau:

```bash
git add wwwroot/images
git commit -m "Thêm bộ ảnh sản phẩm, danh mục, thương hiệu, avatar, banner"
git push
```

Các thành viên khác chỉ cần `git pull`. Nếu `git status` không thấy thư mục `wwwroot/images`, hãy mở file `.gitignore` và xóa dòng chặn thư mục này (ví dụ `wwwroot/images/` hoặc `*.jpg`).

## 3. Cấu trúc thư mục

```text
wwwroot/images/
├── san-pham/      232 ảnh JPG 800x800   -> HinhAnhSanPham.DuongDanAnh
├── loai/           14 ảnh PNG 400x400   -> LoaiSanPham.HinhAnh (nền trong suốt)
├── thuong-hieu/    17 ảnh PNG 400x200   -> ThuongHieu.Logo (nền trong suốt)
├── avatar/         12 ảnh JPG 256x256   -> TaiKhoan.AnhDaiDien
├── banner/          3 ảnh JPG 1920x600  -> dùng trong code trang chủ (không có trong database)
└── no-image.jpg       ảnh JPG 800x800   -> ảnh dự phòng khi thiếu ảnh
```

Danh sách đầy đủ từng file, kèm bảng và mã bản ghi tương ứng, nằm trong `danh-sach-anh.csv` (mở được bằng Excel).

## 4. Ảnh sản phẩm

Tên file = `DuongDan` của sản phẩm + `-<số thứ tự>.jpg`. Mỗi sản phẩm có 2 đến 4 ảnh, số thứ tự trùng với `HinhAnhSanPham.ThuTu + 1`:

| Số | Nội dung | Dùng ở đâu |
| --- | --- | --- |
| `-1` | Ảnh chính, thiết bị trên nền trắng (`LaAnhChinh = 1`) | Trang chủ, danh sách, giỏ hàng, đơn hàng |
| `-2` | Thiết bị trong không gian sử dụng (phòng khách, bếp, phòng tắm...) | Thư viện ảnh trang chi tiết |
| `-3` | Thẻ thông số kỹ thuật, lấy từ cột `ThongSoKyThuat` | Thư viện ảnh trang chi tiết |
| `-4` | Thẻ cam kết: chính hãng, bảo hành, xuất xứ, giao lắp | Thư viện ảnh trang chi tiết |

Hình thiết bị được vẽ theo đúng thông số của từng sản phẩm, ví dụ tủ ngăn đá trên/dưới/side by side, máy giặt cửa trên/cửa trước, bếp từ đơn/đôi, quạt đứng/treo tường/quạt điều hòa, robot/máy hút không dây/máy hút có dây, bình nóng lạnh vuông/ngang.

## 5. Dùng trong View (Razor)

Ảnh chính và ảnh dự phòng:

```html
<img src="@sp.AnhChinh" alt="@sp.TenSanPham" loading="lazy"
     onerror="this.onerror=null;this.src='/images/no-image.jpg'" />
```

Banner trang chủ:

```html
<img src="~/images/banner/banner-1.jpg" alt="Điện gia dụng chính hãng" class="w-100" />
```

## 6. Thay bằng ảnh thật

- Chép file mới **đè lên đúng tên cũ** là xong, không phải sửa database.
- Giữ đúng kích thước: ảnh sản phẩm vuông 800x800, nền trắng, JPG dưới 200 KB.
- Nếu ảnh mới là `.webp` hoặc `.png`, có thể đổi đuôi hàng loạt trong database:
  `UPDATE HinhAnhSanPham SET DuongDanAnh = REPLACE(DuongDanAnh, '.jpg', '.webp');`

## 7. Lưu ý

- Đây là **hình minh họa tự vẽ**, không phải ảnh chụp sản phẩm thật. Mỗi ảnh có ghi chú nhỏ "Hình minh họa".
- Ảnh trong `thuong-hieu/` chỉ là tên hãng viết bằng chữ, không phải logo gốc của hãng. Logo thật là nhãn hiệu đã đăng ký; nếu cần, lấy bản chính thức trên trang của hãng.
- Ảnh sản phẩm thêm mới qua trang Admin sẽ do chức năng tải ảnh lên tạo ra, không có trong bộ này.
