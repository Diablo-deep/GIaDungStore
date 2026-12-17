/* =====================================================================================
   ĐỒ ÁN LẬP TRÌNH WEB - WEBSITE QUẢN LÝ CÁC MẶT HÀNG ĐIỆN GIA DỤNG
   Công nghệ : ASP.NET Core MVC + C# + Microsoft SQL Server (2016 trở lên)
   Database  : QuanLyDienGiaDung
  
     BỘ SCRIPT GỒM 2 FILE:
     01_TaoDatabase.sql : PHẦN 0 -> 6  (tạo database + dữ liệu mẫu)
     02_KiemThu_ThongKe.sql       : PHẦN 7 -> 8  (kiểm thử chức năng + thống kê)

   CẤU TRÚC
     PHẦN 0. Tạo database
     PHẦN 1. Tạo bảng
     PHẦN 2. Chỉ mục (index) phục vụ tìm kiếm, lọc, thống kê
     PHẦN 3. View dùng chung cho web
     PHẦN 4. Stored procedure nghiệp vụ (đăng ký, giỏ hàng, đặt hàng, đổi trạng thái, nhập kho)
     PHẦN 5. Dữ liệu mẫu
     PHẦN 6. Kiểm tra tính toàn vẹn dữ liệu mẫu
     PHẦN 7. Truy vấn kiểm thử SELECT / INSERT / UPDATE / DELETE (chạy trong transaction rồi ROLLBACK)
     PHẦN 8. Truy vấn thống kê, báo cáo

   TÀI KHOẢN MẪU ĐỂ ĐĂNG NHẬP (mật khẩu đã được băm)
     Quản trị viên : admin            / Admin@123
     Nhân viên     : nv.thuha         / NhanVien@123   (và các tài khoản nv.* khác)
     Khách hàng    : thaohoangngoc    / KhachHang@123  (mọi tài khoản MaVaiTro = 3 đều dùng mật khẩu này)
     Khách có sản phẩm hết hàng trong giỏ (để test lỗi đặt hàng): trangdangthu / KhachHang@123

   QUY MÔ DỮ LIỆU MẪU (~2.080 dòng): 66 tài khoản, 100 địa chỉ, 14 loại, 17 thương hiệu, 79 sản phẩm,
     232 ảnh, 8 nhà cung cấp, 24 phiếu nhập, 10 mã khuyến mãi, 197 đơn hàng (11/2025 - 10/2026),
     298 dòng chi tiết đơn, 729 dòng lịch sử trạng thái, 111 đánh giá, 43 dòng giỏ hàng.
   Chuỗi băm theo định dạng PasswordHasher V3 của ASP.NET Core Identity
   (PBKDF2-HMACSHA512, 100.000 vòng lặp, salt 16 byte, ngẫu nhiên riêng cho từng tài khoản).
   Trong C#: new PasswordHasher<TaiKhoan>().VerifyHashedPassword(tk, tk.MatKhauHash, matKhauNhap)
===================================================================================== */

SET NOCOUNT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

/* =====================================================================================
   PHẦN 0. TẠO DATABASE
   - Collation Vietnamese_CI_AS: sắp xếp/so sánh chuỗi tiếng Việt đúng, không phân biệt hoa thường.
===================================================================================== */
USE master;
GO
IF DB_ID(N'QuanLyDienGiaDung') IS NOT NULL
BEGIN
    ALTER DATABASE QuanLyDienGiaDung SET SINGLE_USER WITH ROLLBACK IMMEDIATE;
    DROP DATABASE QuanLyDienGiaDung;
END
GO
CREATE DATABASE QuanLyDienGiaDung COLLATE Vietnamese_CI_AS;
GO
USE QuanLyDienGiaDung;
GO

/* =====================================================================================
   PHẦN 1. TẠO BẢNG
   Quy ước:
   - Tên bảng/cột: tiếng Việt không dấu, PascalCase (TaiKhoan, MaTaiKhoan...) -> EF Core scaffold đẹp.
   - Khóa chính: Ma + TenBang, kiểu INT IDENTITY (trừ VaiTro dùng mã cố định 1-2-3).
   - Tiền tệ: DECIMAL(18,0) vì VNĐ không có phần lẻ (C# map sang decimal).
   - Ngày giờ: DATETIME2(0) (C# map sang DateTime).
   - Mã trạng thái: VARCHAR không dấu (ChoXacNhan, DaGiao...) để so sánh trong code;
     tên hiển thị tiếng Việt do tầng giao diện quy đổi.
   - Tên ràng buộc: PK_, FK_, UQ_, CK_, DF_ để đọc thông báo lỗi dễ hiểu.
   Thứ tự tạo: bảng cha trước, bảng con sau.
===================================================================================== */

/* 1.1 VaiTro - danh mục vai trò (phân quyền). Mã cố định để code [Authorize(Roles = "...")] dùng được. */
CREATE TABLE VaiTro (
    MaVaiTro     INT           NOT NULL,
    TenVaiTro    VARCHAR(30)   NOT NULL,          -- mã dùng trong code: QuanTriVien / NhanVien / KhachHang
    TenHienThi   NVARCHAR(50)  NOT NULL,
    MoTa         NVARCHAR(255) NULL,
    CONSTRAINT PK_VaiTro PRIMARY KEY (MaVaiTro),
    CONSTRAINT UQ_VaiTro_TenVaiTro UNIQUE (TenVaiTro),
    CONSTRAINT CK_VaiTro_MaVaiTro CHECK (MaVaiTro > 0)
);
GO

/* 1.2 TaiKhoan - tài khoản đăng nhập của cả khách hàng, nhân viên và quản trị viên.
   MaVaiTro mặc định = 3 (KhachHang): người tự đăng ký luôn là khách hàng. */
CREATE TABLE TaiKhoan (
    MaTaiKhoan       INT IDENTITY(1,1) NOT NULL,
    TenDangNhap      VARCHAR(50)    NOT NULL,
    Email            VARCHAR(100)   NOT NULL,
    MatKhauHash      VARCHAR(256)   NOT NULL,     -- chuỗi băm PBKDF2 (Base64), KHÔNG lưu mật khẩu gốc
    HoTen            NVARCHAR(100)  NOT NULL,
    SoDienThoai      VARCHAR(10)    NOT NULL,
    GioiTinh         NVARCHAR(10)   NULL,
    NgaySinh         DATE           NULL,
    AnhDaiDien       VARCHAR(255)   NULL,
    MaVaiTro         INT            NOT NULL CONSTRAINT DF_TaiKhoan_MaVaiTro DEFAULT (3),
    TrangThai        BIT            NOT NULL CONSTRAINT DF_TaiKhoan_TrangThai DEFAULT (1),  -- 1: hoạt động, 0: bị khóa
    NgayTao          DATETIME2(0)   NOT NULL CONSTRAINT DF_TaiKhoan_NgayTao DEFAULT (SYSDATETIME()),
    LanDangNhapCuoi  DATETIME2(0)   NULL,
    CONSTRAINT PK_TaiKhoan PRIMARY KEY (MaTaiKhoan),
    CONSTRAINT UQ_TaiKhoan_TenDangNhap UNIQUE (TenDangNhap),
    CONSTRAINT UQ_TaiKhoan_Email UNIQUE (Email),
    CONSTRAINT UQ_TaiKhoan_SoDienThoai UNIQUE (SoDienThoai),
    CONSTRAINT FK_TaiKhoan_VaiTro FOREIGN KEY (MaVaiTro) REFERENCES VaiTro(MaVaiTro),
    CONSTRAINT CK_TaiKhoan_TenDangNhap CHECK (LEN(TenDangNhap) >= 4 AND TenDangNhap NOT LIKE '% %'),
    CONSTRAINT CK_TaiKhoan_Email CHECK (Email LIKE '%_@_%._%' AND Email NOT LIKE '% %'),
    CONSTRAINT CK_TaiKhoan_SoDienThoai CHECK (SoDienThoai LIKE '0[1-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9]'),
    CONSTRAINT CK_TaiKhoan_GioiTinh CHECK (GioiTinh IN (N'Nam', N'Nữ', N'Khác')),
    CONSTRAINT CK_TaiKhoan_NgaySinh CHECK (NgaySinh > '1900-01-01' AND NgaySinh < CAST(GETDATE() AS DATE)),
    CONSTRAINT CK_TaiKhoan_MatKhauHash CHECK (LEN(MatKhauHash) >= 40)
);
GO

/* 1.3 DiaChi - sổ địa chỉ giao hàng của khách (1 tài khoản - nhiều địa chỉ, tối đa 1 địa chỉ mặc định).
   Theo mô hình hành chính 2 cấp (từ 01/07/2025): Tỉnh/Thành phố -> Phường/Xã. */
CREATE TABLE DiaChi (
    MaDiaChi       INT IDENTITY(1,1) NOT NULL,
    MaTaiKhoan     INT            NOT NULL,
    TenNguoiNhan   NVARCHAR(100)  NOT NULL,
    SoDienThoai    VARCHAR(10)    NOT NULL,
    DiaChiChiTiet  NVARCHAR(200)  NOT NULL,      -- số nhà, tên đường, tổ/ấp
    PhuongXa       NVARCHAR(100)  NOT NULL,
    TinhThanh      NVARCHAR(100)  NOT NULL,
    LaMacDinh      BIT            NOT NULL CONSTRAINT DF_DiaChi_LaMacDinh DEFAULT (0),
    CONSTRAINT PK_DiaChi PRIMARY KEY (MaDiaChi),
    CONSTRAINT FK_DiaChi_TaiKhoan FOREIGN KEY (MaTaiKhoan) REFERENCES TaiKhoan(MaTaiKhoan) ON DELETE CASCADE,
    CONSTRAINT CK_DiaChi_SoDienThoai CHECK (SoDienThoai LIKE '0[1-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9]')
);
GO

/* 1.4 LoaiSanPham - danh mục loại sản phẩm (Tủ lạnh, Máy giặt...). */
CREATE TABLE LoaiSanPham (
    MaLoai        INT IDENTITY(1,1) NOT NULL,
    TenLoai       NVARCHAR(100)  NOT NULL,
    DuongDan      VARCHAR(120)   NOT NULL,       -- slug cho URL thân thiện: /loai/tu-lanh
    MoTa          NVARCHAR(500)  NULL,
    HinhAnh       VARCHAR(255)   NULL,
    ThuTuHienThi  INT            NOT NULL CONSTRAINT DF_LoaiSanPham_ThuTu DEFAULT (0),
    TrangThai     BIT            NOT NULL CONSTRAINT DF_LoaiSanPham_TrangThai DEFAULT (1),
    CONSTRAINT PK_LoaiSanPham PRIMARY KEY (MaLoai),
    CONSTRAINT UQ_LoaiSanPham_TenLoai UNIQUE (TenLoai),
    CONSTRAINT UQ_LoaiSanPham_DuongDan UNIQUE (DuongDan),
    CONSTRAINT CK_LoaiSanPham_DuongDan CHECK (DuongDan COLLATE Latin1_General_BIN NOT LIKE '%[^a-z0-9-]%'),
    CONSTRAINT CK_LoaiSanPham_ThuTu CHECK (ThuTuHienThi >= 0)
);
GO

/* 1.5 ThuongHieu - thương hiệu/nhà sản xuất. */
CREATE TABLE ThuongHieu (
    MaThuongHieu   INT IDENTITY(1,1) NOT NULL,
    TenThuongHieu  NVARCHAR(100)  NOT NULL,
    DuongDan       VARCHAR(120)   NOT NULL,
    QuocGia        NVARCHAR(50)   NULL,
    Logo           VARCHAR(255)   NULL,
    MoTa           NVARCHAR(500)  NULL,
    TrangThai      BIT            NOT NULL CONSTRAINT DF_ThuongHieu_TrangThai DEFAULT (1),
    CONSTRAINT PK_ThuongHieu PRIMARY KEY (MaThuongHieu),
    CONSTRAINT UQ_ThuongHieu_TenThuongHieu UNIQUE (TenThuongHieu),
    CONSTRAINT UQ_ThuongHieu_DuongDan UNIQUE (DuongDan),
    CONSTRAINT CK_ThuongHieu_DuongDan CHECK (DuongDan COLLATE Latin1_General_BIN NOT LIKE '%[^a-z0-9-]%')
);
GO

/* 1.6 SanPham - mặt hàng điện gia dụng. SoLuongTon được cập nhật bởi stored procedure
   (nhập kho +, đặt hàng -, hủy đơn +). TrangThai = 0 nghĩa là ngừng kinh doanh (xóa mềm). */
CREATE TABLE SanPham (
    MaSanPham       INT IDENTITY(1,1) NOT NULL,
    MaSKU           VARCHAR(50)    NOT NULL,      -- mã hàng/model, duy nhất
    TenSanPham      NVARCHAR(200)  NOT NULL,
    DuongDan        VARCHAR(220)   NOT NULL,
    MaLoai          INT            NOT NULL,
    MaThuongHieu    INT            NOT NULL,
    GiaBan          DECIMAL(18,0)  NOT NULL,
    GiaKhuyenMai    DECIMAL(18,0)  NULL,          -- NULL = không khuyến mãi
    SoLuongTon      INT            NOT NULL CONSTRAINT DF_SanPham_SoLuongTon DEFAULT (0),
    BaoHanhThang    INT            NOT NULL CONSTRAINT DF_SanPham_BaoHanh DEFAULT (12),
    XuatXu          NVARCHAR(50)   NULL,
    MoTaNgan        NVARCHAR(500)  NULL,
    MoTaChiTiet     NVARCHAR(MAX)  NULL,
    ThongSoKyThuat  NVARCHAR(MAX)  NULL,          -- chuỗi JSON: {"Dung tích":"236 lít", ...}
    LuotXem         INT            NOT NULL CONSTRAINT DF_SanPham_LuotXem DEFAULT (0),
    NoiBat          BIT            NOT NULL CONSTRAINT DF_SanPham_NoiBat DEFAULT (0),
    TrangThai       BIT            NOT NULL CONSTRAINT DF_SanPham_TrangThai DEFAULT (1),
    NgayTao         DATETIME2(0)   NOT NULL CONSTRAINT DF_SanPham_NgayTao DEFAULT (SYSDATETIME()),
    NgayCapNhat     DATETIME2(0)   NULL,
    CONSTRAINT PK_SanPham PRIMARY KEY (MaSanPham),
    CONSTRAINT UQ_SanPham_MaSKU UNIQUE (MaSKU),
    CONSTRAINT UQ_SanPham_DuongDan UNIQUE (DuongDan),
    CONSTRAINT FK_SanPham_LoaiSanPham FOREIGN KEY (MaLoai) REFERENCES LoaiSanPham(MaLoai),
    CONSTRAINT FK_SanPham_ThuongHieu FOREIGN KEY (MaThuongHieu) REFERENCES ThuongHieu(MaThuongHieu),
    CONSTRAINT CK_SanPham_GiaBan CHECK (GiaBan > 0),
    CONSTRAINT CK_SanPham_GiaKhuyenMai CHECK (GiaKhuyenMai IS NULL OR (GiaKhuyenMai > 0 AND GiaKhuyenMai < GiaBan)),
    CONSTRAINT CK_SanPham_SoLuongTon CHECK (SoLuongTon >= 0),
    CONSTRAINT CK_SanPham_BaoHanh CHECK (BaoHanhThang BETWEEN 0 AND 120),
    CONSTRAINT CK_SanPham_LuotXem CHECK (LuotXem >= 0),
    CONSTRAINT CK_SanPham_DuongDan CHECK (DuongDan COLLATE Latin1_General_BIN NOT LIKE '%[^a-z0-9-]%'),
    CONSTRAINT CK_SanPham_ThongSo CHECK (ThongSoKyThuat IS NULL OR ISJSON(ThongSoKyThuat) = 1)
);
GO

/* 1.7 HinhAnhSanPham - bộ sưu tập ảnh của sản phẩm (1 sản phẩm - nhiều ảnh, đúng 1 ảnh chính). */
CREATE TABLE HinhAnhSanPham (
    MaHinhAnh    INT IDENTITY(1,1) NOT NULL,
    MaSanPham    INT           NOT NULL,
    DuongDanAnh  VARCHAR(255)  NOT NULL,
    ThuTu        INT           NOT NULL CONSTRAINT DF_HinhAnhSanPham_ThuTu DEFAULT (0),
    LaAnhChinh   BIT           NOT NULL CONSTRAINT DF_HinhAnhSanPham_LaAnhChinh DEFAULT (0),
    CONSTRAINT PK_HinhAnhSanPham PRIMARY KEY (MaHinhAnh),
    CONSTRAINT FK_HinhAnhSanPham_SanPham FOREIGN KEY (MaSanPham) REFERENCES SanPham(MaSanPham) ON DELETE CASCADE,
    CONSTRAINT UQ_HinhAnhSanPham_DuongDanAnh UNIQUE (DuongDanAnh),
    CONSTRAINT CK_HinhAnhSanPham_ThuTu CHECK (ThuTu >= 0)
);
GO

/* 1.8 GioHang - giỏ hàng của khách đã đăng nhập. Mỗi dòng = 1 sản phẩm trong giỏ của 1 tài khoản.
   (Khách chưa đăng nhập: lưu giỏ tạm trong Session/Cookie, khi đăng nhập thì gộp vào bảng này.) */
CREATE TABLE GioHang (
    MaGioHang    INT IDENTITY(1,1) NOT NULL,
    MaTaiKhoan   INT           NOT NULL,
    MaSanPham    INT           NOT NULL,
    SoLuong      INT           NOT NULL CONSTRAINT DF_GioHang_SoLuong DEFAULT (1),
    NgayThem     DATETIME2(0)  NOT NULL CONSTRAINT DF_GioHang_NgayThem DEFAULT (SYSDATETIME()),
    CONSTRAINT PK_GioHang PRIMARY KEY (MaGioHang),
    CONSTRAINT UQ_GioHang_TaiKhoan_SanPham UNIQUE (MaTaiKhoan, MaSanPham),
    CONSTRAINT FK_GioHang_TaiKhoan FOREIGN KEY (MaTaiKhoan) REFERENCES TaiKhoan(MaTaiKhoan) ON DELETE CASCADE,
    CONSTRAINT FK_GioHang_SanPham FOREIGN KEY (MaSanPham) REFERENCES SanPham(MaSanPham) ON DELETE CASCADE,
    CONSTRAINT CK_GioHang_SoLuong CHECK (SoLuong BETWEEN 1 AND 99)
);
GO

/* 1.9 KhuyenMai - mã giảm giá (voucher) áp dụng cho đơn hàng. */
CREATE TABLE KhuyenMai (
    MaKhuyenMai      INT IDENTITY(1,1) NOT NULL,
    MaCode           VARCHAR(30)    NOT NULL,
    TenKhuyenMai     NVARCHAR(150)  NOT NULL,
    MoTa             NVARCHAR(500)  NULL,
    LoaiGiam         VARCHAR(10)    NOT NULL,     -- PhanTram | SoTien
    GiaTriGiam       DECIMAL(18,0)  NOT NULL,     -- % (1-100) hoặc số tiền
    GiamToiDa        DECIMAL(18,0)  NULL,         -- trần giảm cho loại PhanTram
    DonHangToiThieu  DECIMAL(18,0)  NOT NULL CONSTRAINT DF_KhuyenMai_DonToiThieu DEFAULT (0),
    SoLuong          INT            NOT NULL,     -- tổng số lượt được dùng
    DaSuDung         INT            NOT NULL CONSTRAINT DF_KhuyenMai_DaSuDung DEFAULT (0),
    NgayBatDau       DATETIME2(0)   NOT NULL,
    NgayKetThuc      DATETIME2(0)   NOT NULL,
    TrangThai        BIT            NOT NULL CONSTRAINT DF_KhuyenMai_TrangThai DEFAULT (1),
    NgayTao          DATETIME2(0)   NOT NULL CONSTRAINT DF_KhuyenMai_NgayTao DEFAULT (SYSDATETIME()),
    CONSTRAINT PK_KhuyenMai PRIMARY KEY (MaKhuyenMai),
    CONSTRAINT UQ_KhuyenMai_MaCode UNIQUE (MaCode),
    CONSTRAINT CK_KhuyenMai_MaCode CHECK (MaCode COLLATE Latin1_General_BIN NOT LIKE '%[^A-Z0-9]%'),  -- chỉ chữ IN HOA và số
    CONSTRAINT CK_KhuyenMai_LoaiGiam CHECK (LoaiGiam IN ('PhanTram', 'SoTien')),
    CONSTRAINT CK_KhuyenMai_GiaTriGiam CHECK (GiaTriGiam > 0 AND (LoaiGiam = 'SoTien' OR GiaTriGiam <= 100)),
    CONSTRAINT CK_KhuyenMai_GiamToiDa CHECK (GiamToiDa IS NULL OR GiamToiDa > 0),
    CONSTRAINT CK_KhuyenMai_DonToiThieu CHECK (DonHangToiThieu >= 0),
    CONSTRAINT CK_KhuyenMai_SoLuong CHECK (SoLuong > 0 AND DaSuDung >= 0 AND DaSuDung <= SoLuong),
    CONSTRAINT CK_KhuyenMai_ThoiGian CHECK (NgayKetThuc > NgayBatDau)
);
GO

/* 1.10 DonHang - đơn đặt hàng. Thông tin người nhận được CHỤP LẠI (snapshot) tại thời điểm đặt,
   để sau này khách sửa/xóa địa chỉ trong sổ thì đơn cũ vẫn giữ đúng địa chỉ đã giao.
   SoDonHang (DH000001...) và TongThanhToan là cột tính toán, SQL Server tự sinh. */
CREATE TABLE DonHang (
    MaDonHang            INT IDENTITY(1,1) NOT NULL,
    SoDonHang            AS (CASE WHEN MaDonHang < 1000000
                                  THEN 'DH' + RIGHT('00000' + CAST(MaDonHang AS VARCHAR(10)), 6)
                                  ELSE 'DH' + CAST(MaDonHang AS VARCHAR(10)) END) PERSISTED,
    MaTaiKhoan           INT            NOT NULL,
    MaKhuyenMai          INT            NULL,
    TenNguoiNhan         NVARCHAR(100)  NOT NULL,
    SoDienThoaiNhan      VARCHAR(10)    NOT NULL,
    DiaChiGiaoHang       NVARCHAR(400)  NOT NULL,
    NgayDat              DATETIME2(0)   NOT NULL CONSTRAINT DF_DonHang_NgayDat DEFAULT (SYSDATETIME()),
    TongTienHang         DECIMAL(18,0)  NOT NULL,     -- = SUM(ChiTietDonHang.ThanhTien)
    PhiVanChuyen         DECIMAL(18,0)  NOT NULL CONSTRAINT DF_DonHang_PhiVanChuyen DEFAULT (0),
    TienGiam             DECIMAL(18,0)  NOT NULL CONSTRAINT DF_DonHang_TienGiam DEFAULT (0),
    TongThanhToan        AS (TongTienHang + PhiVanChuyen - TienGiam) PERSISTED,
    PhuongThucThanhToan  VARCHAR(20)    NOT NULL CONSTRAINT DF_DonHang_PTTT DEFAULT ('COD'),
    TrangThaiThanhToan   VARCHAR(20)    NOT NULL CONSTRAINT DF_DonHang_TTTT DEFAULT ('ChuaThanhToan'),
    TrangThai            VARCHAR(20)    NOT NULL CONSTRAINT DF_DonHang_TrangThai DEFAULT ('ChoXacNhan'),
    GhiChu               NVARCHAR(500)  NULL,
    LyDoHuy              NVARCHAR(500)  NULL,
    NgayCapNhat          DATETIME2(0)   NULL,
    CONSTRAINT PK_DonHang PRIMARY KEY (MaDonHang),
    CONSTRAINT UQ_DonHang_SoDonHang UNIQUE (SoDonHang),
    CONSTRAINT FK_DonHang_TaiKhoan FOREIGN KEY (MaTaiKhoan) REFERENCES TaiKhoan(MaTaiKhoan),
    CONSTRAINT FK_DonHang_KhuyenMai FOREIGN KEY (MaKhuyenMai) REFERENCES KhuyenMai(MaKhuyenMai),
    CONSTRAINT CK_DonHang_SoDienThoai CHECK (SoDienThoaiNhan LIKE '0[1-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9]'),
    CONSTRAINT CK_DonHang_TongTienHang CHECK (TongTienHang >= 0),
    CONSTRAINT CK_DonHang_PhiVanChuyen CHECK (PhiVanChuyen >= 0),
    CONSTRAINT CK_DonHang_TienGiam CHECK (TienGiam >= 0 AND TienGiam <= TongTienHang),
    CONSTRAINT CK_DonHang_PTTT CHECK (PhuongThucThanhToan IN ('COD', 'ChuyenKhoan', 'VNPay', 'MoMo')),
    CONSTRAINT CK_DonHang_TTTT CHECK (TrangThaiThanhToan IN ('ChuaThanhToan', 'DaThanhToan', 'DaHoanTien')),
    CONSTRAINT CK_DonHang_TrangThai CHECK (TrangThai IN ('ChoXacNhan', 'DaXacNhan', 'DangGiao', 'DaGiao', 'DaHuy')),
    CONSTRAINT CK_DonHang_LyDoHuy CHECK (TrangThai <> 'DaHuy' OR LyDoHuy IS NOT NULL),
    CONSTRAINT CK_DonHang_HoanTien CHECK (TrangThaiThanhToan <> 'DaHoanTien' OR TrangThai = 'DaHuy'),
    CONSTRAINT CK_DonHang_DaGiaoDaThanhToan CHECK (TrangThai <> 'DaGiao' OR TrangThaiThanhToan = 'DaThanhToan'),
    CONSTRAINT CK_DonHang_KhuyenMaiTienGiam CHECK (MaKhuyenMai IS NOT NULL OR TienGiam = 0)
);
GO

/* 1.11 ChiTietDonHang - các sản phẩm trong một đơn. DonGia là giá TẠI THỜI ĐIỂM ĐẶT
   (sản phẩm đổi giá sau này không làm sai đơn cũ). Khóa chính ghép (MaDonHang, MaSanPham). */
CREATE TABLE ChiTietDonHang (
    MaDonHang  INT            NOT NULL,
    MaSanPham  INT            NOT NULL,
    SoLuong    INT            NOT NULL,
    DonGia     DECIMAL(18,0)  NOT NULL,
    ThanhTien  AS (SoLuong * DonGia) PERSISTED,
    CONSTRAINT PK_ChiTietDonHang PRIMARY KEY (MaDonHang, MaSanPham),
    CONSTRAINT FK_ChiTietDonHang_DonHang FOREIGN KEY (MaDonHang) REFERENCES DonHang(MaDonHang) ON DELETE CASCADE,
    CONSTRAINT FK_ChiTietDonHang_SanPham FOREIGN KEY (MaSanPham) REFERENCES SanPham(MaSanPham),
    CONSTRAINT CK_ChiTietDonHang_SoLuong CHECK (SoLuong > 0),
    CONSTRAINT CK_ChiTietDonHang_DonGia CHECK (DonGia >= 0)
);
GO

/* 1.12 LichSuDonHang - nhật ký mỗi lần đơn đổi trạng thái (ai đổi, lúc nào, ghi chú).
   Phục vụ trang "Theo dõi đơn hàng" của khách và kiểm soát nội bộ. */
CREATE TABLE LichSuDonHang (
    MaLichSu      INT IDENTITY(1,1) NOT NULL,
    MaDonHang     INT            NOT NULL,
    TrangThaiCu   VARCHAR(20)    NULL,            -- NULL ở bản ghi đầu tiên (lúc tạo đơn)
    TrangThaiMoi  VARCHAR(20)    NOT NULL,
    MaTaiKhoan    INT            NULL,            -- người thực hiện; NULL = hệ thống
    GhiChu        NVARCHAR(300)  NULL,
    ThoiGian      DATETIME2(0)   NOT NULL CONSTRAINT DF_LichSuDonHang_ThoiGian DEFAULT (SYSDATETIME()),
    CONSTRAINT PK_LichSuDonHang PRIMARY KEY (MaLichSu),
    CONSTRAINT FK_LichSuDonHang_DonHang FOREIGN KEY (MaDonHang) REFERENCES DonHang(MaDonHang) ON DELETE CASCADE,
    CONSTRAINT FK_LichSuDonHang_TaiKhoan FOREIGN KEY (MaTaiKhoan) REFERENCES TaiKhoan(MaTaiKhoan),
    CONSTRAINT CK_LichSuDonHang_TrangThaiCu CHECK (TrangThaiCu IS NULL OR TrangThaiCu IN ('ChoXacNhan', 'DaXacNhan', 'DangGiao', 'DaGiao', 'DaHuy')),
    CONSTRAINT CK_LichSuDonHang_TrangThaiMoi CHECK (TrangThaiMoi IN ('ChoXacNhan', 'DaXacNhan', 'DangGiao', 'DaGiao', 'DaHuy'))
);
GO

/* 1.13 DanhGia - đánh giá sản phẩm. Khóa ngoại ghép (MaDonHang, MaSanPham) trỏ tới ChiTietDonHang
   => CHỈ đánh giá được sản phẩm thực sự có trong đơn đã mua; mỗi sản phẩm trong một đơn đánh giá 1 lần.
   Người đánh giá lấy qua DonHang.MaTaiKhoan (không lưu lặp lại -> đạt chuẩn 3NF). */
CREATE TABLE DanhGia (
    MaDanhGia    INT IDENTITY(1,1) NOT NULL,
    MaDonHang    INT             NOT NULL,
    MaSanPham    INT             NOT NULL,
    SoSao        TINYINT         NOT NULL,
    NoiDung      NVARCHAR(1000)  NULL,
    NgayDanhGia  DATETIME2(0)    NOT NULL CONSTRAINT DF_DanhGia_NgayDanhGia DEFAULT (SYSDATETIME()),
    PhanHoi      NVARCHAR(1000)  NULL,          -- shop trả lời
    NgayPhanHoi  DATETIME2(0)    NULL,
    TrangThai    BIT             NOT NULL CONSTRAINT DF_DanhGia_TrangThai DEFAULT (1),  -- 1: hiển thị, 0: bị ẩn
    CONSTRAINT PK_DanhGia PRIMARY KEY (MaDanhGia),
    CONSTRAINT UQ_DanhGia_DonHang_SanPham UNIQUE (MaDonHang, MaSanPham),
    CONSTRAINT FK_DanhGia_ChiTietDonHang FOREIGN KEY (MaDonHang, MaSanPham)
        REFERENCES ChiTietDonHang(MaDonHang, MaSanPham) ON DELETE CASCADE,
    CONSTRAINT CK_DanhGia_SoSao CHECK (SoSao BETWEEN 1 AND 5),
    CONSTRAINT CK_DanhGia_PhanHoi CHECK ((PhanHoi IS NULL AND NgayPhanHoi IS NULL) OR (PhanHoi IS NOT NULL AND NgayPhanHoi IS NOT NULL))
);
GO

/* 1.14 NhaCungCap - nơi cửa hàng nhập hàng về. */
CREATE TABLE NhaCungCap (
    MaNhaCungCap   INT IDENTITY(1,1) NOT NULL,
    TenNhaCungCap  NVARCHAR(150)  NOT NULL,
    NguoiLienHe    NVARCHAR(100)  NULL,
    SoDienThoai    VARCHAR(15)    NOT NULL,
    Email          VARCHAR(100)   NULL,
    DiaChi         NVARCHAR(300)  NULL,
    MaSoThue       VARCHAR(14)    NOT NULL,
    TrangThai      BIT            NOT NULL CONSTRAINT DF_NhaCungCap_TrangThai DEFAULT (1),
    CONSTRAINT PK_NhaCungCap PRIMARY KEY (MaNhaCungCap),
    CONSTRAINT UQ_NhaCungCap_TenNhaCungCap UNIQUE (TenNhaCungCap),
    CONSTRAINT UQ_NhaCungCap_MaSoThue UNIQUE (MaSoThue),
    CONSTRAINT CK_NhaCungCap_SoDienThoai CHECK (LEN(SoDienThoai) >= 10 AND SoDienThoai NOT LIKE '%[^0-9]%'),
    CONSTRAINT CK_NhaCungCap_Email CHECK (Email IS NULL OR Email LIKE '%_@_%._%'),
    CONSTRAINT CK_NhaCungCap_MaSoThue CHECK (LEN(MaSoThue) IN (10, 14) AND MaSoThue NOT LIKE '%[^0-9-]%')
);
GO

/* 1.15 PhieuNhap - phiếu nhập kho (đầu phiếu). */
CREATE TABLE PhieuNhap (
    MaPhieuNhap   INT IDENTITY(1,1) NOT NULL,
    SoPhieuNhap   AS (CASE WHEN MaPhieuNhap < 1000000
                           THEN 'PN' + RIGHT('00000' + CAST(MaPhieuNhap AS VARCHAR(10)), 6)
                           ELSE 'PN' + CAST(MaPhieuNhap AS VARCHAR(10)) END) PERSISTED,
    MaNhaCungCap  INT            NOT NULL,
    MaTaiKhoan    INT            NOT NULL,       -- nhân viên lập phiếu
    NgayNhap      DATETIME2(0)   NOT NULL CONSTRAINT DF_PhieuNhap_NgayNhap DEFAULT (SYSDATETIME()),
    GhiChu        NVARCHAR(500)  NULL,
    CONSTRAINT PK_PhieuNhap PRIMARY KEY (MaPhieuNhap),
    CONSTRAINT UQ_PhieuNhap_SoPhieuNhap UNIQUE (SoPhieuNhap),
    CONSTRAINT FK_PhieuNhap_NhaCungCap FOREIGN KEY (MaNhaCungCap) REFERENCES NhaCungCap(MaNhaCungCap),
    CONSTRAINT FK_PhieuNhap_TaiKhoan FOREIGN KEY (MaTaiKhoan) REFERENCES TaiKhoan(MaTaiKhoan)
);
GO

/* 1.16 ChiTietPhieuNhap - các sản phẩm trong một phiếu nhập, kèm giá nhập (giá vốn). */
CREATE TABLE ChiTietPhieuNhap (
    MaPhieuNhap  INT            NOT NULL,
    MaSanPham    INT            NOT NULL,
    SoLuong      INT            NOT NULL,
    GiaNhap      DECIMAL(18,0)  NOT NULL,
    ThanhTien    AS (SoLuong * GiaNhap) PERSISTED,
    CONSTRAINT PK_ChiTietPhieuNhap PRIMARY KEY (MaPhieuNhap, MaSanPham),
    CONSTRAINT FK_ChiTietPhieuNhap_PhieuNhap FOREIGN KEY (MaPhieuNhap) REFERENCES PhieuNhap(MaPhieuNhap) ON DELETE CASCADE,
    CONSTRAINT FK_ChiTietPhieuNhap_SanPham FOREIGN KEY (MaSanPham) REFERENCES SanPham(MaSanPham),
    CONSTRAINT CK_ChiTietPhieuNhap_SoLuong CHECK (SoLuong > 0),
    CONSTRAINT CK_ChiTietPhieuNhap_GiaNhap CHECK (GiaNhap > 0)
);
GO

/* =====================================================================================
   PHẦN 2. CHỈ MỤC (INDEX)
   SQL Server tự tạo index cho PRIMARY KEY và UNIQUE, nhưng KHÔNG tự tạo cho khóa ngoại.
   Các index dưới đây tăng tốc JOIN theo khóa ngoại, lọc sản phẩm, tra cứu đơn và thống kê.
===================================================================================== */
CREATE INDEX IX_TaiKhoan_MaVaiTro         ON TaiKhoan(MaVaiTro);
CREATE INDEX IX_DiaChi_MaTaiKhoan         ON DiaChi(MaTaiKhoan);
-- Mỗi tài khoản chỉ có tối đa 1 địa chỉ mặc định (filtered unique index)
CREATE UNIQUE INDEX UX_DiaChi_MacDinh     ON DiaChi(MaTaiKhoan) WHERE LaMacDinh = 1;
CREATE INDEX IX_SanPham_MaLoai            ON SanPham(MaLoai, TrangThai) INCLUDE (GiaBan, GiaKhuyenMai);
CREATE INDEX IX_SanPham_MaThuongHieu      ON SanPham(MaThuongHieu, TrangThai);
CREATE INDEX IX_SanPham_NoiBat            ON SanPham(NoiBat, TrangThai);
CREATE INDEX IX_HinhAnhSanPham_MaSanPham  ON HinhAnhSanPham(MaSanPham, ThuTu);
-- Mỗi sản phẩm chỉ có tối đa 1 ảnh chính
CREATE UNIQUE INDEX UX_HinhAnhSanPham_AnhChinh ON HinhAnhSanPham(MaSanPham) WHERE LaAnhChinh = 1;
CREATE INDEX IX_GioHang_MaSanPham         ON GioHang(MaSanPham);
CREATE INDEX IX_DonHang_MaTaiKhoan        ON DonHang(MaTaiKhoan, NgayDat DESC);
CREATE INDEX IX_DonHang_TrangThai_NgayDat ON DonHang(TrangThai, NgayDat) INCLUDE (TongTienHang, PhiVanChuyen, TienGiam);
CREATE INDEX IX_DonHang_MaKhuyenMai       ON DonHang(MaKhuyenMai);
CREATE INDEX IX_ChiTietDonHang_MaSanPham  ON ChiTietDonHang(MaSanPham) INCLUDE (SoLuong, DonGia);
CREATE INDEX IX_LichSuDonHang_MaDonHang   ON LichSuDonHang(MaDonHang, ThoiGian);
CREATE INDEX IX_LichSuDonHang_MaTaiKhoan  ON LichSuDonHang(MaTaiKhoan);
CREATE INDEX IX_DanhGia_MaSanPham         ON DanhGia(MaSanPham, TrangThai) INCLUDE (SoSao);
CREATE INDEX IX_PhieuNhap_MaNhaCungCap    ON PhieuNhap(MaNhaCungCap);
CREATE INDEX IX_PhieuNhap_MaTaiKhoan      ON PhieuNhap(MaTaiKhoan);
CREATE INDEX IX_ChiTietPhieuNhap_MaSanPham ON ChiTietPhieuNhap(MaSanPham);
GO

/* =====================================================================================
   PHẦN 3. VIEW
   View giúp Controller/Repository truy vấn gọn hơn: không phải JOIN lại nhiều lần.
===================================================================================== */

/* 3.1 vw_SanPham - thông tin sản phẩm đầy đủ cho trang danh sách / chi tiết. */
CREATE VIEW vw_SanPham
AS
SELECT
    sp.MaSanPham, sp.MaSKU, sp.TenSanPham, sp.DuongDan,
    sp.MaLoai, l.TenLoai, l.DuongDan AS DuongDanLoai,
    sp.MaThuongHieu, th.TenThuongHieu,
    sp.GiaBan, sp.GiaKhuyenMai,
    COALESCE(sp.GiaKhuyenMai, sp.GiaBan) AS GiaHienTai,
    CASE WHEN sp.GiaKhuyenMai IS NULL THEN 0
         ELSE CAST(ROUND((sp.GiaBan - sp.GiaKhuyenMai) * 100.0 / sp.GiaBan, 0) AS INT) END AS PhanTramGiam,
    sp.SoLuongTon, sp.BaoHanhThang, sp.XuatXu, sp.MoTaNgan,
    sp.LuotXem, sp.NoiBat, sp.TrangThai, sp.NgayTao,
    anh.DuongDanAnh AS AnhChinh,
    ISNULL(ban.SoLuongDaBan, 0) AS SoLuongDaBan,
    ISNULL(dg.SoLuotDanhGia, 0) AS SoLuotDanhGia,
    CAST(ISNULL(dg.DiemTrungBinh, 0) AS DECIMAL(3,1)) AS DiemTrungBinh
FROM SanPham sp
JOIN LoaiSanPham l  ON l.MaLoai = sp.MaLoai
JOIN ThuongHieu th  ON th.MaThuongHieu = sp.MaThuongHieu
LEFT JOIN HinhAnhSanPham anh ON anh.MaSanPham = sp.MaSanPham AND anh.LaAnhChinh = 1
LEFT JOIN (
    SELECT ct.MaSanPham, SUM(ct.SoLuong) AS SoLuongDaBan
    FROM ChiTietDonHang ct
    JOIN DonHang dh ON dh.MaDonHang = ct.MaDonHang
    WHERE dh.TrangThai <> 'DaHuy'
    GROUP BY ct.MaSanPham
) ban ON ban.MaSanPham = sp.MaSanPham
LEFT JOIN (
    SELECT MaSanPham, COUNT(*) AS SoLuotDanhGia, AVG(CAST(SoSao AS DECIMAL(4,2))) AS DiemTrungBinh
    FROM DanhGia
    WHERE TrangThai = 1
    GROUP BY MaSanPham
) dg ON dg.MaSanPham = sp.MaSanPham;
GO

/* 3.2 vw_DonHang - đơn hàng kèm thông tin khách, tên trạng thái tiếng Việt, số mặt hàng. */
CREATE VIEW vw_DonHang
AS
SELECT
    dh.MaDonHang, dh.SoDonHang, dh.NgayDat,
    dh.MaTaiKhoan, tk.HoTen AS TenKhachHang, tk.Email, tk.SoDienThoai,
    dh.TenNguoiNhan, dh.SoDienThoaiNhan, dh.DiaChiGiaoHang,
    dh.TongTienHang, dh.PhiVanChuyen, dh.TienGiam, dh.TongThanhToan,
    km.MaCode AS MaCodeKhuyenMai,
    dh.PhuongThucThanhToan, dh.TrangThaiThanhToan,
    dh.TrangThai,
    CASE dh.TrangThai
        WHEN 'ChoXacNhan' THEN N'Chờ xác nhận'
        WHEN 'DaXacNhan'  THEN N'Đã xác nhận'
        WHEN 'DangGiao'   THEN N'Đang giao'
        WHEN 'DaGiao'     THEN N'Đã giao'
        WHEN 'DaHuy'      THEN N'Đã hủy'
    END AS TenTrangThai,
    (SELECT COUNT(*) FROM ChiTietDonHang ct WHERE ct.MaDonHang = dh.MaDonHang) AS SoMatHang,
    (SELECT SUM(ct.SoLuong) FROM ChiTietDonHang ct WHERE ct.MaDonHang = dh.MaDonHang) AS TongSoLuong,
    dh.GhiChu, dh.LyDoHuy, dh.NgayCapNhat
FROM DonHang dh
JOIN TaiKhoan tk ON tk.MaTaiKhoan = dh.MaTaiKhoan
LEFT JOIN KhuyenMai km ON km.MaKhuyenMai = dh.MaKhuyenMai;
GO

/* =====================================================================================
   PHẦN 4. STORED PROCEDURE NGHIỆP VỤ
   Các thao tác đụng nhiều bảng cùng lúc (đặt hàng, hủy đơn, nhập kho) được gói trong
   TRANSACTION để "hoặc thành công hết, hoặc không thay đổi gì". Lỗi nghiệp vụ dùng THROW
   với mã 5xxxx; trong C# bắt SqlException và hiển thị ex.Message cho người dùng.
   Gọi từ EF Core: _context.Database.ExecuteSqlInterpolatedAsync($"EXEC sp_... {thamSo}")
===================================================================================== */

/* 4.1 Đăng ký khách hàng: vai trò LUÔN là KhachHang (3), bất kể dữ liệu gửi lên từ form.
   Mật khẩu được băm ở tầng C# (PasswordHasher) trước khi truyền vào @MatKhauHash. */
CREATE PROCEDURE sp_DangKyKhachHang
    @TenDangNhap  VARCHAR(50),
    @Email        VARCHAR(100),
    @MatKhauHash  VARCHAR(256),
    @HoTen        NVARCHAR(100),
    @SoDienThoai  VARCHAR(10),
    @MaTaiKhoan   INT = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    IF EXISTS (SELECT 1 FROM TaiKhoan WHERE TenDangNhap = @TenDangNhap)
        THROW 50001, N'Tên đăng nhập đã tồn tại.', 1;
    IF EXISTS (SELECT 1 FROM TaiKhoan WHERE Email = @Email)
        THROW 50002, N'Email đã được sử dụng.', 1;
    IF EXISTS (SELECT 1 FROM TaiKhoan WHERE SoDienThoai = @SoDienThoai)
        THROW 50003, N'Số điện thoại đã được sử dụng.', 1;

    INSERT INTO TaiKhoan (TenDangNhap, Email, MatKhauHash, HoTen, SoDienThoai, MaVaiTro)
    VALUES (@TenDangNhap, @Email, @MatKhauHash, @HoTen, @SoDienThoai, 3);  -- 3 = KhachHang

    SET @MaTaiKhoan = SCOPE_IDENTITY();
END
GO

/* 4.2 Thêm sản phẩm vào giỏ: nếu đã có thì cộng dồn số lượng; kiểm tra tồn kho. */
CREATE PROCEDURE sp_ThemVaoGioHang
    @MaTaiKhoan  INT,
    @MaSanPham   INT,
    @SoLuong     INT = 1
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Ton INT, @DangCo INT;

    IF @SoLuong IS NULL OR @SoLuong <= 0
        THROW 50010, N'Số lượng phải lớn hơn 0.', 1;

    SELECT @Ton = SoLuongTon FROM SanPham WHERE MaSanPham = @MaSanPham AND TrangThai = 1;
    IF @Ton IS NULL
        THROW 50011, N'Sản phẩm không tồn tại hoặc đã ngừng kinh doanh.', 1;

    SELECT @DangCo = SoLuong FROM GioHang WHERE MaTaiKhoan = @MaTaiKhoan AND MaSanPham = @MaSanPham;
    IF ISNULL(@DangCo, 0) + @SoLuong > @Ton
        THROW 50012, N'Số lượng vượt quá tồn kho hiện có.', 1;

    IF @DangCo IS NULL
        INSERT INTO GioHang (MaTaiKhoan, MaSanPham, SoLuong) VALUES (@MaTaiKhoan, @MaSanPham, @SoLuong);
    ELSE
        UPDATE GioHang SET SoLuong = SoLuong + @SoLuong, NgayThem = SYSDATETIME()
        WHERE MaTaiKhoan = @MaTaiKhoan AND MaSanPham = @MaSanPham;
END
GO

/* 4.3 Đặt hàng từ giỏ hàng (trang Checkout):
   kiểm tra giỏ, địa chỉ, tồn kho, mã giảm giá -> tạo DonHang + ChiTietDonHang -> trừ kho
   -> tăng lượt dùng mã -> ghi lịch sử -> xóa giỏ. Tất cả trong 1 transaction. */
CREATE PROCEDURE sp_DatHang
    @MaTaiKhoan           INT,
    @MaDiaChi             INT,
    @PhuongThucThanhToan  VARCHAR(20) = 'COD',
    @MaCodeKhuyenMai      VARCHAR(30) = NULL,
    @GhiChu               NVARCHAR(500) = NULL,
    @MaDonHang            INT = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @SoDong INT, @TongTienHang DECIMAL(18,0), @PhiVanChuyen DECIMAL(18,0),
            @TienGiam DECIMAL(18,0) = 0, @MaKhuyenMai INT = NULL,
            @LoaiGiam VARCHAR(10), @GiaTriGiam DECIMAL(18,0), @GiamToiDa DECIMAL(18,0),
            @DonToiThieu DECIMAL(18,0),
            @TenNguoiNhan NVARCHAR(100), @SoDienThoai VARCHAR(10), @DiaChi NVARCHAR(400);

    BEGIN TRY
        BEGIN TRANSACTION;

        IF NOT EXISTS (SELECT 1 FROM TaiKhoan WHERE MaTaiKhoan = @MaTaiKhoan AND TrangThai = 1 AND MaVaiTro = 3)
            THROW 50019, N'Tài khoản không hợp lệ, đã bị khóa hoặc không phải tài khoản khách hàng.', 1;

        IF @PhuongThucThanhToan NOT IN ('COD', 'ChuyenKhoan', 'VNPay', 'MoMo')
            THROW 50020, N'Phương thức thanh toán không hợp lệ.', 1;

        SELECT @SoDong = COUNT(*) FROM GioHang WHERE MaTaiKhoan = @MaTaiKhoan;
        IF @SoDong = 0
            THROW 50021, N'Giỏ hàng đang trống.', 1;

        SELECT @TenNguoiNhan = TenNguoiNhan,
               @SoDienThoai  = SoDienThoai,
               @DiaChi       = DiaChiChiTiet + N', ' + PhuongXa + N', ' + TinhThanh
        FROM DiaChi
        WHERE MaDiaChi = @MaDiaChi AND MaTaiKhoan = @MaTaiKhoan;
        IF @TenNguoiNhan IS NULL
            THROW 50022, N'Địa chỉ giao hàng không hợp lệ.', 1;

        -- Trừ kho có điều kiện: chỉ trừ khi đủ hàng và sản phẩm còn kinh doanh.
        -- Nếu số dòng được cập nhật < số dòng trong giỏ => có sản phẩm không đủ hàng.
        UPDATE sp
        SET sp.SoLuongTon = sp.SoLuongTon - gh.SoLuong,
            sp.NgayCapNhat = SYSDATETIME()
        FROM SanPham sp
        JOIN GioHang gh ON gh.MaSanPham = sp.MaSanPham
        WHERE gh.MaTaiKhoan = @MaTaiKhoan
          AND sp.TrangThai = 1
          AND sp.SoLuongTon >= gh.SoLuong;
        IF @@ROWCOUNT <> @SoDong
            THROW 50023, N'Có sản phẩm trong giỏ đã hết hàng, không đủ số lượng hoặc ngừng kinh doanh.', 1;

        SELECT @TongTienHang = SUM(gh.SoLuong * COALESCE(sp.GiaKhuyenMai, sp.GiaBan))
        FROM GioHang gh
        JOIN SanPham sp ON sp.MaSanPham = gh.MaSanPham
        WHERE gh.MaTaiKhoan = @MaTaiKhoan;

        -- Mã giảm giá (nếu có)
        IF @MaCodeKhuyenMai IS NOT NULL AND LTRIM(RTRIM(@MaCodeKhuyenMai)) <> ''
        BEGIN
            SELECT @MaKhuyenMai = MaKhuyenMai, @LoaiGiam = LoaiGiam, @GiaTriGiam = GiaTriGiam,
                   @GiamToiDa = GiamToiDa, @DonToiThieu = DonHangToiThieu
            FROM KhuyenMai WITH (UPDLOCK, ROWLOCK)
            WHERE MaCode = @MaCodeKhuyenMai
              AND TrangThai = 1
              AND SYSDATETIME() BETWEEN NgayBatDau AND NgayKetThuc
              AND DaSuDung < SoLuong;

            IF @MaKhuyenMai IS NULL
                THROW 50024, N'Mã giảm giá không tồn tại, đã hết hạn hoặc hết lượt sử dụng.', 1;
            IF @TongTienHang < @DonToiThieu
                THROW 50025, N'Đơn hàng chưa đạt giá trị tối thiểu để dùng mã giảm giá.', 1;

            SET @TienGiam = CASE WHEN @LoaiGiam = 'PhanTram'
                                 THEN ROUND(@TongTienHang * @GiaTriGiam / 100, -3)
                                 ELSE @GiaTriGiam END;
            IF @GiamToiDa IS NOT NULL AND @TienGiam > @GiamToiDa SET @TienGiam = @GiamToiDa;
            IF @TienGiam > @TongTienHang SET @TienGiam = @TongTienHang;
        END

        -- Phí vận chuyển: miễn phí cho đơn từ 1.000.000đ, còn lại 30.000đ
        SET @PhiVanChuyen = CASE WHEN @TongTienHang >= 1000000 THEN 0 ELSE 30000 END;

        INSERT INTO DonHang (MaTaiKhoan, MaKhuyenMai, TenNguoiNhan, SoDienThoaiNhan, DiaChiGiaoHang,
                             TongTienHang, PhiVanChuyen, TienGiam, PhuongThucThanhToan, GhiChu)
        VALUES (@MaTaiKhoan, @MaKhuyenMai, @TenNguoiNhan, @SoDienThoai, @DiaChi,
                @TongTienHang, @PhiVanChuyen, @TienGiam, @PhuongThucThanhToan, @GhiChu);
        SET @MaDonHang = SCOPE_IDENTITY();

        INSERT INTO ChiTietDonHang (MaDonHang, MaSanPham, SoLuong, DonGia)
        SELECT @MaDonHang, gh.MaSanPham, gh.SoLuong, COALESCE(sp.GiaKhuyenMai, sp.GiaBan)
        FROM GioHang gh
        JOIN SanPham sp ON sp.MaSanPham = gh.MaSanPham
        WHERE gh.MaTaiKhoan = @MaTaiKhoan;

        IF @MaKhuyenMai IS NOT NULL
            UPDATE KhuyenMai SET DaSuDung = DaSuDung + 1 WHERE MaKhuyenMai = @MaKhuyenMai;

        INSERT INTO LichSuDonHang (MaDonHang, TrangThaiCu, TrangThaiMoi, MaTaiKhoan, GhiChu)
        VALUES (@MaDonHang, NULL, 'ChoXacNhan', @MaTaiKhoan, N'Khách hàng đặt hàng');

        DELETE FROM GioHang WHERE MaTaiKhoan = @MaTaiKhoan;

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO

/* 4.4 Cập nhật trạng thái đơn hàng theo đúng luồng:
       ChoXacNhan -> DaXacNhan -> DangGiao -> DaGiao
       ChoXacNhan / DaXacNhan / DangGiao -> DaHuy
   - Khách hàng chỉ được HỦY đơn CỦA MÌNH khi đơn còn "ChoXacNhan".
   - Hủy đơn: hoàn lại tồn kho, trả lại lượt dùng mã giảm giá, đơn đã trả tiền -> DaHoanTien.
   - Giao thành công: đơn COD chuyển sang DaThanhToan. */
CREATE PROCEDURE sp_CapNhatTrangThaiDonHang
    @MaDonHang     INT,
    @TrangThaiMoi  VARCHAR(20),
    @MaNguoiThucHien INT,
    @GhiChu        NVARCHAR(300) = NULL      -- bắt buộc khi hủy (lý do hủy)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @TrangThaiCu VARCHAR(20), @MaKhachHang INT, @MaKhuyenMai INT, @VaiTro INT;

    BEGIN TRY
        BEGIN TRANSACTION;

        SELECT @TrangThaiCu = TrangThai, @MaKhachHang = MaTaiKhoan, @MaKhuyenMai = MaKhuyenMai
        FROM DonHang WITH (UPDLOCK, ROWLOCK)
        WHERE MaDonHang = @MaDonHang;
        IF @TrangThaiCu IS NULL
            THROW 50030, N'Không tìm thấy đơn hàng.', 1;

        SELECT @VaiTro = MaVaiTro FROM TaiKhoan WHERE MaTaiKhoan = @MaNguoiThucHien AND TrangThai = 1;
        IF @VaiTro IS NULL
            THROW 50031, N'Người thực hiện không hợp lệ hoặc tài khoản đã bị khóa.', 1;

        IF NOT (   (@TrangThaiCu = 'ChoXacNhan' AND @TrangThaiMoi IN ('DaXacNhan', 'DaHuy'))
                OR (@TrangThaiCu = 'DaXacNhan'  AND @TrangThaiMoi IN ('DangGiao', 'DaHuy'))
                OR (@TrangThaiCu = 'DangGiao'   AND @TrangThaiMoi IN ('DaGiao', 'DaHuy')))
            THROW 50032, N'Không thể chuyển đơn hàng sang trạng thái này.', 1;

        IF @VaiTro = 3 AND NOT (@MaNguoiThucHien = @MaKhachHang AND @TrangThaiCu = 'ChoXacNhan' AND @TrangThaiMoi = 'DaHuy')
            THROW 50033, N'Khách hàng chỉ được hủy đơn của mình khi đơn đang chờ xác nhận.', 1;

        IF @TrangThaiMoi = 'DaHuy' AND (@GhiChu IS NULL OR LTRIM(RTRIM(@GhiChu)) = '')
            THROW 50034, N'Vui lòng nhập lý do hủy đơn.', 1;

        UPDATE DonHang
        SET TrangThai = @TrangThaiMoi,
            LyDoHuy = CASE WHEN @TrangThaiMoi = 'DaHuy' THEN @GhiChu ELSE LyDoHuy END,
            TrangThaiThanhToan = CASE
                WHEN @TrangThaiMoi = 'DaGiao' THEN 'DaThanhToan'
                WHEN @TrangThaiMoi = 'DaHuy' AND TrangThaiThanhToan = 'DaThanhToan' THEN 'DaHoanTien'
                ELSE TrangThaiThanhToan END,
            NgayCapNhat = SYSDATETIME()
        WHERE MaDonHang = @MaDonHang;

        IF @TrangThaiMoi = 'DaHuy'
        BEGIN
            UPDATE sp
            SET sp.SoLuongTon = sp.SoLuongTon + ct.SoLuong,
                sp.NgayCapNhat = SYSDATETIME()
            FROM SanPham sp
            JOIN ChiTietDonHang ct ON ct.MaSanPham = sp.MaSanPham
            WHERE ct.MaDonHang = @MaDonHang;

            IF @MaKhuyenMai IS NOT NULL
                UPDATE KhuyenMai SET DaSuDung = DaSuDung - 1
                WHERE MaKhuyenMai = @MaKhuyenMai AND DaSuDung > 0;
        END

        INSERT INTO LichSuDonHang (MaDonHang, TrangThaiCu, TrangThaiMoi, MaTaiKhoan, GhiChu)
        VALUES (@MaDonHang, @TrangThaiCu, @TrangThaiMoi, @MaNguoiThucHien, @GhiChu);

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO

/* 4.5 Nhập kho 1 dòng hàng vào phiếu nhập đã tạo: thêm/cộng dồn ChiTietPhieuNhap và tăng tồn kho. */
CREATE PROCEDURE sp_NhapKho
    @MaPhieuNhap  INT,
    @MaSanPham    INT,
    @SoLuong      INT,
    @GiaNhap      DECIMAL(18,0)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    BEGIN TRY
        BEGIN TRANSACTION;

        IF NOT EXISTS (SELECT 1 FROM PhieuNhap WHERE MaPhieuNhap = @MaPhieuNhap)
            THROW 50040, N'Phiếu nhập không tồn tại.', 1;
        IF NOT EXISTS (SELECT 1 FROM SanPham WHERE MaSanPham = @MaSanPham)
            THROW 50041, N'Sản phẩm không tồn tại.', 1;
        IF @SoLuong IS NULL OR @SoLuong <= 0 OR @GiaNhap IS NULL OR @GiaNhap <= 0
            THROW 50042, N'Số lượng và giá nhập phải lớn hơn 0.', 1;

        IF EXISTS (SELECT 1 FROM ChiTietPhieuNhap WHERE MaPhieuNhap = @MaPhieuNhap AND MaSanPham = @MaSanPham)
            UPDATE ChiTietPhieuNhap
            SET GiaNhap = (SoLuong * GiaNhap + @SoLuong * @GiaNhap) / (SoLuong + @SoLuong),  -- giá bình quân
                SoLuong = SoLuong + @SoLuong
            WHERE MaPhieuNhap = @MaPhieuNhap AND MaSanPham = @MaSanPham;
        ELSE
            INSERT INTO ChiTietPhieuNhap (MaPhieuNhap, MaSanPham, SoLuong, GiaNhap)
            VALUES (@MaPhieuNhap, @MaSanPham, @SoLuong, @GiaNhap);

        UPDATE SanPham
        SET SoLuongTon = SoLuongTon + @SoLuong, NgayCapNhat = SYSDATETIME()
        WHERE MaSanPham = @MaSanPham;

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END
GO

/* 4.6 Thống kê doanh thu 12 tháng của một năm (dùng cho biểu đồ trang Admin Dashboard).
   Doanh thu chỉ tính đơn ĐÃ GIAO; tháng không có đơn vẫn hiện với giá trị 0. */
CREATE PROCEDURE sp_ThongKeDoanhThuTheoThang
    @Nam INT
AS
BEGIN
    SET NOCOUNT ON;
    WITH DanhSachThang AS (
        SELECT 1 AS Thang
        UNION ALL
        SELECT Thang + 1 FROM DanhSachThang WHERE Thang < 12
    )
    SELECT t.Thang,
           COUNT(dh.MaDonHang)                 AS SoDonHang,
           ISNULL(SUM(dh.TongThanhToan), 0)    AS DoanhThu
    FROM DanhSachThang t
    LEFT JOIN DonHang dh
           ON YEAR(dh.NgayDat) = @Nam AND MONTH(dh.NgayDat) = t.Thang AND dh.TrangThai = 'DaGiao'
    GROUP BY t.Thang
    ORDER BY t.Thang;
END
GO
/* =====================================================================================
   PHẦN 5. DỮ LIỆU MẪU
   - Dùng SET IDENTITY_INSERT ON để chèn khóa chính cố định -> khóa ngoại luôn tham chiếu đúng,
     nhóm BA/FE có thể viết test case theo mã cụ thể (ví dụ: MaSanPham = 1, MaDonHang = 100).
   - Ngày giờ viết theo chuẩn ISO 8601 ('2026-10-20T08:30:00') nên không phụ thuộc cài đặt ngôn ngữ.
   - Thứ tự chèn: bảng cha trước, bảng con sau (giống thứ tự tạo bảng).
   - Đường dẫn ảnh là đường dẫn tương đối trong wwwroot (FE đặt ảnh thật hoặc ảnh placeholder).
===================================================================================== */
USE QuanLyDienGiaDung;
GO

/* ---- 5.1 VaiTro: Vai trò (3 vai trò cố định) - 3 dòng ---- */
INSERT INTO VaiTro (MaVaiTro, TenVaiTro, TenHienThi, MoTa) VALUES
(1, 'QuanTriVien', N'Quản trị viên', N'Toàn quyền quản lý hệ thống: tài khoản, phân quyền, danh mục, sản phẩm, đơn hàng, báo cáo'),
(2, 'NhanVien', N'Nhân viên', N'Xử lý đơn hàng, nhập kho, cập nhật sản phẩm; không được quản lý tài khoản và phân quyền'),
(3, 'KhachHang', N'Khách hàng', N'Mua sắm: xem sản phẩm, giỏ hàng, đặt hàng, theo dõi đơn, đánh giá sản phẩm');
GO

/* ---- 5.2 TaiKhoan: Tài khoản: 2 quản trị viên, 4 nhân viên, 60 khách hàng (2 khách bị khóa) - 66 dòng ---- */
SET IDENTITY_INSERT TaiKhoan ON;
INSERT INTO TaiKhoan (MaTaiKhoan, TenDangNhap, Email, MatKhauHash, HoTen, SoDienThoai, GioiTinh, NgaySinh, AnhDaiDien, MaVaiTro, TrangThai, NgayTao, LanDangNhapCuoi) VALUES
(1, 'admin', 'admin@dienmaygiadung.vn', 'AQAAAAIAAYagAAAAEMZ1vqbRUDZ7D6bby34UJQjouigDWYbgT7oxnlme9KBLH2TULwmLmAWYRDbVBXppbA==', N'Nguyễn Quản Trị', '0358313618', N'Nam', '1990-05-12', NULL, 1, 1, '2025-09-01T08:00:00', '2026-10-20T15:30:00'),
(2, 'quantri.minh', 'minh.quantri@dienmaygiadung.vn', 'AQAAAAIAAYagAAAAEDihq4c2JwwJKPf3Hb6/RHchdkHFbhaPuBejwZf4RSaczu3UTJx5HwJPt+GVOTryHQ==', N'Trần Quang Minh', '0384371531', N'Nam', '1988-11-03', NULL, 1, 1, '2025-09-02T08:00:00', '2026-10-17T17:30:00'),
(3, 'nv.thuha', 'thuha.nv@dienmaygiadung.vn', 'AQAAAAIAAYagAAAAEIH/NP51N3f0UitPkZryIxd7JPe65DaGB8e309xsvDkCg5nQd3wzpmIzXV8A6kFSdQ==', N'Lê Thu Hà', '0915131630', N'Nữ', '1997-02-18', NULL, 2, 1, '2025-09-03T08:00:00', '2026-10-15T16:30:00'),
(4, 'nv.quockhanh', 'quockhanh.nv@dienmaygiadung.vn', 'AQAAAAIAAYagAAAAEOWKooFmnSGsKGZkNb+mLkjFNBRAKSd7/ZT9ZMAzG8XixonyeMaCbDd9UBlA28uNxg==', N'Phạm Quốc Khánh', '0867576773', N'Nam', '1995-07-25', NULL, 2, 1, '2025-09-03T08:00:00', '2026-10-16T10:30:00'),
(5, 'nv.ngoclan', 'ngoclan.nv@dienmaygiadung.vn', 'AQAAAAIAAYagAAAAENsEhTIQucajr4uMJd1YLAwO/D0Ld20Bcled7OlXXLr6a6NDQSHUghX3luPBh/2oZg==', N'Võ Ngọc Lan', '0942787924', N'Nữ', '1999-09-09', NULL, 2, 1, '2025-09-03T08:00:00', '2026-10-19T16:30:00'),
(6, 'nv.ductri', 'ductri.nv@dienmaygiadung.vn', 'AQAAAAIAAYagAAAAEEZBqnGtc4qxOWF6VThwoBcIsVpZEXvdInEKfJR2Np3f6bL0gKtgUVCAUDi8+twL1A==', N'Đặng Đức Trí', '0337711686', N'Nam', '1996-12-30', NULL, 2, 1, '2025-09-03T08:00:00', '2026-10-20T11:30:00'),
(7, 'trangdangthu', 'trangdangthu@gmail.com', 'AQAAAAIAAYagAAAAEMzZJV3vt7LSLermioUY/HmAq4RU5TVZHlsFl0R5HT7BGTHxoBzt/izh16BF0TFckA==', N'Đặng Thu Trang', '0812271781', N'Nữ', '1974-06-17', NULL, 3, 1, '2025-09-26T05:37:16', '2026-05-11T10:02:55'),
(8, 'thaohoangngoc', 'thaohoangngoc@gmail.com', 'AQAAAAIAAYagAAAAEPKxU4/TI7wPiifnrOYP2t0W7FyePjTpYkInljQcFTXejt1V+04GSoitzw6T37ZUgA==', N'Hoàng Ngọc Thảo', '0960143417', N'Nữ', '1974-10-19', '/images/avatar/thaohoangngoc.jpg', 3, 1, '2025-10-04T02:43:43', '2026-03-25T23:06:46'),
(9, 'nhanvohuu', 'nhanvohuu@gmail.com', 'AQAAAAIAAYagAAAAEN8XnQGG+41WsHP6EE7kcU2Lv38V7ZU8+QoCQnpopviHJC+8Z5pPQzEiQA2yCMoIDg==', N'Võ Hữu Nhân', '0842437407', N'Nam', '1981-11-23', NULL, 3, 1, '2025-10-05T02:48:34', '2026-03-25T04:51:44'),
(10, 'cuongduonghoang', 'cuongduonghoang@yahoo.com', 'AQAAAAIAAYagAAAAEMLXChRAL7ICpoVJkVACs3oMQYSEipG3kjnyLd9UNDo/eCh8WAUkJNuPj6gTT9sbbQ==', N'Dương Hoàng Cường', '0946403995', N'Nam', '1971-03-15', NULL, 3, 1, '2025-10-07T14:47:43', '2026-05-11T04:42:16'),
(11, 'thinhdinhminh', 'thinhdinhminh@gmail.com', 'AQAAAAIAAYagAAAAEHbM9oZJsPGkGo50hDnjjNZan4Tq9fseHRiwwa3VvWK/WfRf+TYskPoQ3MefGZlrDA==', N'Đinh Minh Thịnh', '0813243791', N'Nam', '1982-07-08', NULL, 3, 1, '2025-10-08T00:02:58', '2026-04-22T00:58:08'),
(12, 'trangdinhthu', 'trangdinhthu@gmail.com', 'AQAAAAIAAYagAAAAEKPAi4yUvTIKogsAbCykAAw074X1L0oo/J9rWlaOrpNxQBH4d+qd/XNwG+xENE+wmg==', N'Đinh Thu Trang', '0978665167', N'Nữ', '1971-02-06', NULL, 3, 1, '2025-10-23T21:36:17', '2026-05-15T01:00:08'),
(13, 'huongduongbao', 'huongduongbao@gmail.com', 'AQAAAAIAAYagAAAAENSlVCf7tbsEp689HU5KeFTlbm3z9Fi78BrNlhYBP0XuRamb9DeydCVWYTqRLbksqw==', N'Dương Bảo Hương', '0828427088', N'Nữ', '1988-10-11', '/images/avatar/huongduongbao.jpg', 3, 1, '2025-10-24T18:28:19', '2025-12-19T05:58:22'),
(14, 'dungnguyenthanh', 'dungnguyenthanh@outlook.com', 'AQAAAAIAAYagAAAAEEtyC/gJ4qWTWagALB7o1ySyO+EVEXu59+tBteAbJsFcSXt56oH2BwjHAq++N1pZcg==', N'Nguyễn Thành Dũng', '0362774786', N'Nam', '1984-12-03', NULL, 3, 1, '2025-10-25T03:55:52', '2026-03-25T16:50:58'),
(15, 'huongngothi', 'huongngothi@gmail.com', 'AQAAAAIAAYagAAAAEAbyALq5xfQUMnUd3OYK9VbgnBeWGb5IjHDtfg/lZQxurwYBaNTR1uCRI76qS2yuBw==', N'Ngô Thị Hương', '0913341093', N'Nữ', '1985-04-16', NULL, 3, 1, '2025-10-26T15:19:13', NULL),
(16, 'sonvovan', 'sonvovan@gmail.com', 'AQAAAAIAAYagAAAAEL8+EBVaTKVKLCrJIeqpE2Qh5l1PjXZGiHhcsc4pzh3uhnm/sNcRh0D01cH9dwq/fA==', N'Võ Văn Sơn', '0776184594', N'Nam', '1997-04-26', NULL, 3, 1, '2025-10-31T19:05:39', '2026-02-27T02:06:03'),
(17, 'nhanvuduc', 'nhanvuduc@yahoo.com', 'AQAAAAIAAYagAAAAEEDNG/JaZsNG5hhsd7eE6e/25Lhgw/vT1tOc2J5o7QeA1W9ukNptYWOwIvucyTsPNw==', N'Vũ Đức Nhân', '0778709841', N'Nam', '1982-07-15', '/images/avatar/nhanvuduc.jpg', 3, 1, '2025-11-03T23:38:07', '2026-04-14T04:07:09'),
(18, 'vinhvogia', 'vinhvogia@outlook.com', 'AQAAAAIAAYagAAAAEHRi207yPaFMpcZP9ZFeF9c7gXepnEvPNbVUiEO8AVogCmVRd6ExJrxGDU8WJ953fQ==', N'Võ Gia Vinh', '0889897707', N'Nam', '1975-09-05', NULL, 3, 1, '2025-11-06T02:16:48', '2026-02-07T18:12:54'),
(19, 'quanvuanh', 'quanvuanh@gmail.com', 'AQAAAAIAAYagAAAAEO90vXSFQEhhg4WeCd+Mn+c9M/TWJv/1JP5EMfrwR6dtPo+aeOHEKKt9XzuKPR/tIw==', N'Vũ Anh Quân', '0961746671', N'Nam', '1981-08-10', NULL, 3, 1, '2025-11-06T05:42:03', '2026-05-30T02:51:54'),
(20, 'tientranthi', 'tientranthi@gmail.com', 'AQAAAAIAAYagAAAAEAxYIJ7cmOMTYY8FzvdcZtDeiiDFM/Ei7vfu+pKiLrDiIlEx/9SpB2+ackJnVRb3+g==', N'Trần Thị Tiên', '0906581266', N'Nữ', '1980-01-19', NULL, 3, 1, '2025-11-08T03:37:53', '2026-01-21T04:07:59'),
(21, 'ngatruongthi', 'ngatruongthi@gmail.com', 'AQAAAAIAAYagAAAAEF6BAv8nLRNgo4fngF7fzZSa3gJ863yCr52Y95ZAwVIwwXb6f7hDgLceoKClb5hFSA==', N'Trương Thị Nga', '0988788525', N'Nữ', '1980-01-05', NULL, 3, 1, '2025-11-20T07:48:24', '2026-04-23T05:20:00'),
(22, 'ngandokim', 'ngandokim@gmail.com', 'AQAAAAIAAYagAAAAELiOtsJEQHdSNtNh3Wz58W0PDBGTh3amdzNxzoTPhvs36jtxI9WvuyTmnmwrJVVeyA==', N'Đỗ Kim Ngân', '0332105341', N'Khác', '1994-06-06', '/images/avatar/ngandokim.jpg', 3, 1, '2025-11-21T20:47:23', '2026-03-02T11:44:23'),
(23, 'thinhhoangminh', 'thinhhoangminh@gmail.com', 'AQAAAAIAAYagAAAAECwKzHOFT66LIOU/lUgUk7Wds0fPFj4WL2+ykv5t33fgJ4VIsIPWRqq5rSYqBJjOFA==', N'Hoàng Minh Thịnh', '0358485484', N'Nam', '1992-12-27', NULL, 3, 1, '2025-11-25T00:21:29', '2026-09-22T17:51:12'),
(24, 'giangphanhong', 'giangphanhong@gmail.com', 'AQAAAAIAAYagAAAAEHh30At+lQvXwq/4sUqB+lMh6XvxguyHjwp5RqPTANai36W67oM41gsJJtTUVehN3g==', N'Phan Hồng Giang', '0326196013', N'Nữ', '1975-04-11', NULL, 3, 0, '2025-11-27T13:36:52', '2025-12-21T17:39:33'),
(25, 'datphanhuu', 'datphanhuu@gmail.com', 'AQAAAAIAAYagAAAAEBbqdoCKYDL+ys3C/cGQq5a+erxG7Z39UHKf/0/fnt9v029r/HmuvyK7RU/v/r7igQ==', N'Phan Hữu Đạt', '0798453026', N'Nam', NULL, NULL, 3, 1, '2025-11-29T06:06:36', NULL),
(26, 'phuongphambao', 'phuongphambao@gmail.com', 'AQAAAAIAAYagAAAAEAThKeX6kJ5rA0YVlgxX2oEoJ2/ZDkz++/edZ60eAskErfCSUFC49QqeJqGgXCmWWw==', N'Phạm Bảo Phương', '0938549068', N'Nữ', '1976-12-17', NULL, 3, 1, '2025-11-30T10:51:28', '2026-09-22T08:38:02'),
(27, 'nganhophuong', 'nganhophuong@yahoo.com', 'AQAAAAIAAYagAAAAEJnSeR0UFyiWsL0FKSQTZO07H5IciBkRjoFf7baCYR4xnDndBv9+gM/QoLyogb4bJw==', N'Hồ Phương Ngân', '0975453555', N'Nữ', '2000-07-21', NULL, 3, 0, '2025-12-03T09:01:28', '2026-01-02T05:10:29'),
(28, 'xuanphamthu', 'xuanphamthu@gmail.com', 'AQAAAAIAAYagAAAAEO0MOHP8zszWE/XxQaNDg1Q/D80QVyhpwfqVgTMq24vbsLNjhTWWUeeRGXH7rTx71g==', N'Phạm Thu Xuân', '0912234541', N'Nữ', '1973-05-18', NULL, 3, 1, '2025-12-16T12:12:30', '2025-12-25T23:59:32'),
(29, 'thangtruongquoc', 'thangtruongquoc@gmail.com', 'AQAAAAIAAYagAAAAENh+sEI307UiFumO5ee3hBraSzWKtZ+lJGiMmPFkKVi1pi3mrp7Gl5Ut/oopHNk2WA==', N'Trương Quốc Thắng', '0392213665', N'Nam', '1987-12-22', '/images/avatar/thangtruongquoc.jpg', 3, 1, '2025-12-18T20:05:23', '2026-04-01T11:39:30'),
(30, 'vinhdohoang', 'vinhdohoang@gmail.com', 'AQAAAAIAAYagAAAAEDUOasNOmvavCH31a5iDMjlUUOL+IbggGbqivDdIqoiiYdD9/tdw/RrINkKeA/vtGA==', N'Đỗ Hoàng Vinh', '0839606584', N'Nam', NULL, NULL, 3, 1, '2025-12-19T11:48:35', '2026-02-12T20:27:00'),
(31, 'chaulykim', 'chaulykim@hotmail.com', 'AQAAAAIAAYagAAAAEO+RgxBjXeGXSJoC8ZwoanAtYeStr1xGsly7fMzPGo3599aG8LdiCjxP7U2W7DEvyg==', N'Lý Kim Châu', '0916364906', N'Nữ', '1979-12-10', NULL, 3, 1, '2025-12-23T14:30:28', '2026-08-21T03:12:28'),
(32, 'dungphanhoang', 'dungphanhoang@gmail.com', 'AQAAAAIAAYagAAAAEBujG67VkdiMj6RYavU3mRktcRyweExgeWrDyNtWAj4XrG6mR6+rlzygSj0okttJKg==', N'Phan Hoàng Dũng', '0779547578', N'Nam', '1971-09-05', NULL, 3, 1, '2026-02-10T08:09:14', '2026-09-02T01:57:10'),
(33, 'nhivubao', 'nhivubao@gmail.com', 'AQAAAAIAAYagAAAAELpxN4T8DlySetqdgzmF86QqdAEcPV8M58rq3ySRXOdFnFgPbDmguhSnWU1vrNCwtg==', N'Vũ Bảo Nhi', '0821218687', N'Nữ', '1983-11-19', NULL, 3, 1, '2026-02-10T09:40:00', '2026-06-29T08:58:24'),
(34, 'binhhominh', 'binhhominh@gmail.com', 'AQAAAAIAAYagAAAAEAybO0wyXr0uky4CwIJW0WXXiPeiXKfuGz+U165/vqFz0PK49pW173ZTje5L+jYA7w==', N'Hồ Minh Bình', '0899700746', N'Nam', '2000-12-23', NULL, 3, 1, '2026-02-13T01:40:41', '2026-08-30T19:54:30'),
(35, 'datnguyentuan', 'datnguyentuan@gmail.com', 'AQAAAAIAAYagAAAAEOHO0Fp9njcYGStQjBZKUGjXrIYPVggH3uTl5RwygQGr6qs8sUK6AobVDIDrCfAY9g==', N'Nguyễn Tuấn Đạt', '0963671427', N'Khác', '2000-10-15', NULL, 3, 1, '2026-02-14T23:33:48', NULL),
(36, 'kietnguyenthanh', 'kietnguyenthanh@gmail.com', 'AQAAAAIAAYagAAAAEIqlkXm/T19vEXVBaVS120cNdF2k3NOrqWWWF9JPuWD/HM3tKjT68IaY1puUvcjEzQ==', N'Nguyễn Thành Kiệt', '0840255257', N'Nam', '1985-02-17', '/images/avatar/kietnguyenthanh.jpg', 3, 1, '2026-02-20T06:37:30', '2026-05-18T20:23:17'),
(37, 'mainguyenthanh', 'mainguyenthanh@gmail.com', 'AQAAAAIAAYagAAAAEC66swNEg5+z4kht4iQ0OYNIngL1xUNg0pLeKzwi7jEKyIbTHgum3DzA8iT5koC1HQ==', N'Nguyễn Thanh Mai', '0370401866', N'Nữ', '1982-07-10', NULL, 3, 1, '2026-02-25T06:00:39', '2026-04-16T01:42:26'),
(38, 'lanhothi', 'lanhothi@outlook.com', 'AQAAAAIAAYagAAAAEMwLaVUNwYT3SGuBl915zd6Oh4PJn0b70aBeRZO0fDVDxkKCV+T3q2qmKgHpVpqy7w==', N'Hồ Thị Lan', '0792130335', N'Nữ', NULL, NULL, 3, 1, '2026-03-02T19:24:28', '2026-09-08T18:41:08'),
(39, 'kietdinhquoc', 'kietdinhquoc@gmail.com', 'AQAAAAIAAYagAAAAEKC/myuw0xNqQaUGHtk79IC6Px8gbCMUQED9OJWjzPk7VxP4mGPi/jq1/zpqGDHv9A==', N'Đinh Quốc Kiệt', '0831196470', N'Nam', '1986-01-09', NULL, 3, 1, '2026-03-14T07:06:23', '2026-07-05T07:07:27'),
(40, 'chaulengoc', 'chaulengoc@yahoo.com', 'AQAAAAIAAYagAAAAELZKNzELQsDu/puqXqMSR4Duxqh+A+KSYpN1JrAdKHIvHBiVjouCnW13xjBrp9nufQ==', N'Lê Ngọc Châu', '0827810428', N'Nữ', '1977-06-01', '/images/avatar/chaulengoc.jpg', 3, 1, '2026-04-03T23:47:46', '2026-05-25T20:13:18');
INSERT INTO TaiKhoan (MaTaiKhoan, TenDangNhap, Email, MatKhauHash, HoTen, SoDienThoai, GioiTinh, NgaySinh, AnhDaiDien, MaVaiTro, TrangThai, NgayTao, LanDangNhapCuoi) VALUES
(41, 'binhdinhthanh', 'binhdinhthanh@hotmail.com', 'AQAAAAIAAYagAAAAENqmcShW6qV32azzWAneN7xeE0nBLQ0gZfxN/e35FQlVGpd31L3iJ5vJZIBBpFw7oQ==', N'Đinh Thành Bình', '0827631746', N'Nam', '1992-12-14', '/images/avatar/binhdinhthanh.jpg', 3, 1, '2026-04-13T07:43:41', '2026-05-01T19:51:42'),
(42, 'chautruonghong', 'chautruonghong@gmail.com', 'AQAAAAIAAYagAAAAEKCS5GuYbY8FlZzDSPhPaWLbvYHeGlE2pIRffmBKQJh4Jq8c9z/y6mlg6JXkumYLWg==', N'Trương Hồng Châu', '0868913286', N'Nữ', '2001-09-17', NULL, 3, 1, '2026-04-28T05:59:09', NULL),
(43, 'phuongdomy', 'phuongdomy@gmail.com', 'AQAAAAIAAYagAAAAENAxsrF+GyxK9r621U5xJABe+b+nmlq0Bjxl8gvq4QysNHY/lKj9bO/njlB+7P4T0A==', N'Đỗ Mỹ Phương', '0863254992', N'Nữ', NULL, NULL, 3, 1, '2026-05-01T04:20:51', '2026-05-05T00:03:46'),
(44, 'tritranduc', 'tritranduc@gmail.com', 'AQAAAAIAAYagAAAAEPTTQ5j1nTDukY0YAWzNBstXMcN7o+c93Ho1/3j/KUz0EkD9x0H3b67db7Jx3bg0OQ==', N'Trần Đức Trí', '0768400816', N'Nam', '2005-05-19', NULL, 3, 1, '2026-05-01T22:27:31', '2026-05-10T03:33:40'),
(45, 'maidangkim', 'maidangkim@hotmail.com', 'AQAAAAIAAYagAAAAEEsZJ76GX6VcoN8do5/HYBOm7PB9UNbIKMyDMxbWBgTiKoOHSeBPqUK6641yT6+8sg==', N'Đặng Kim Mai', '0797339632', N'Nữ', '1990-10-12', '/images/avatar/maidangkim.jpg', 3, 1, '2026-05-06T17:02:16', NULL),
(46, 'thaovuthi', 'thaovuthi@yahoo.com', 'AQAAAAIAAYagAAAAEORT0foaVQrA2JZIVQFB4lKK0s5/kSjmOv7g4U/+TcoNzLfQWfV2xSJTABHigFa66g==', N'Vũ Thị Thảo', '0815881300', N'Nữ', '1997-02-24', NULL, 3, 1, '2026-05-08T07:53:01', '2026-09-06T17:58:33'),
(47, 'khangduonggia', 'khangduonggia@gmail.com', 'AQAAAAIAAYagAAAAEC8UXbvzuc6pvYTB12S+2zjlwnq+8BX+5Y2O1wQndRr0NFB8/VrTftt/4xxcuzNnSw==', N'Dương Gia Khang', '0973263010', N'Nam', '1983-09-17', NULL, 3, 1, '2026-05-10T09:10:46', '2026-10-02T02:09:29'),
(48, 'anngohuu', 'anngohuu@gmail.com', 'AQAAAAIAAYagAAAAED/O2jYAQek0N2Sc36aKXdv2rRwKY69xh1TpP0YvCoeraveOvIcebKFdQsksRVUACQ==', N'Ngô Hữu An', '0833223966', N'Nam', '1981-02-03', NULL, 3, 1, '2026-05-25T08:05:09', '2026-08-26T10:02:12'),
(49, 'chauphamthu', 'chauphamthu@yahoo.com', 'AQAAAAIAAYagAAAAEBy4quvwPss0VR9lQdsSzmX3fopTRFLdC8vfmwJx7tJj7ff9tTxIw2RgLhPg/VXJjA==', N'Phạm Thu Châu', '0896069201', N'Nữ', '1973-12-22', NULL, 3, 1, '2026-05-30T22:22:06', NULL),
(50, 'xuanbuithanh', 'xuanbuithanh@gmail.com', 'AQAAAAIAAYagAAAAEI4aybPeB4tw7smqp2zDdvDufNFw4ReA457TM+aD5XKG2pM4XAgoZsLN9E6h6bMVNA==', N'Bùi Thanh Xuân', '0789371820', N'Nữ', '2005-07-10', NULL, 3, 1, '2026-06-10T05:37:41', '2026-07-19T00:39:51'),
(51, 'nhanlevan', 'nhanlevan@outlook.com', 'AQAAAAIAAYagAAAAEIBY6aQphgV9UxzyGIFYX0ZKkWjrt1qnOzqmyn1+Ih1txmZl4O71M2H4sTHisICpHg==', N'Lê Văn Nhân', '0774320775', N'Nam', '1991-03-28', NULL, 3, 1, '2026-06-22T10:14:08', '2026-08-25T15:41:18'),
(52, 'taivoquoc', 'taivoquoc@gmail.com', 'AQAAAAIAAYagAAAAEDW8WdeB2lmDBj9pwMuRVkWwBlSl/miiW2ZVJNBlcCiifbb7rd7hdaBdbd0xM+BqxQ==', N'Võ Quốc Tài', '0778200384', N'Nam', '1971-06-24', NULL, 3, 1, '2026-07-08T15:58:36', '2026-08-08T16:24:54'),
(53, 'thangduongvan', 'thangduongvan@gmail.com', 'AQAAAAIAAYagAAAAECgkGhCEyZkQAwXLgzriIZaMoQYdUN+jJ07aHVeeQ0f8YJZbuWcqkwf/u0sibEHKnQ==', N'Dương Văn Thắng', '0784511405', N'Nam', NULL, NULL, 3, 1, '2026-07-23T16:20:44', '2026-08-09T06:23:44'),
(54, 'xuandobao', 'xuandobao@outlook.com', 'AQAAAAIAAYagAAAAEPRdzLiuey79lFk81KFfLu+qlM0oh/7ajdnJKKQikuqkb1xo/CEprcv6rAFmIi8vgw==', N'Đỗ Bảo Xuân', '0856257781', N'Nữ', '1981-09-09', NULL, 3, 1, '2026-08-06T09:05:57', '2026-09-30T11:50:45'),
(55, 'namngothanh', 'namngothanh@gmail.com', 'AQAAAAIAAYagAAAAEOdQTrYJqBw8ZPShk5CSl9oDZrjQuBj0sUEvhlUEp7+9h3nAx3AEifwA18jQgNOpGA==', N'Ngô Thành Nam', '0891618226', N'Nam', '1980-06-25', NULL, 3, 1, '2026-08-07T02:44:15', '2026-09-20T01:04:07'),
(56, 'anhtruongkim', 'anhtruongkim@hotmail.com', 'AQAAAAIAAYagAAAAEKBiuQ3Gb0tfE8X+4Lyr2Rg5eKvwRMmnFtTfBsrNxEGeD5RL/1vyAYEOgyy5JsdHXQ==', N'Trương Kim Anh', '0353555824', N'Nữ', '1988-03-05', NULL, 3, 1, '2026-08-11T14:47:27', '2026-09-02T02:01:40'),
(57, 'anngoduc', 'anngoduc@yahoo.com', 'AQAAAAIAAYagAAAAEFYqPc0ZU+Y5pwnE3wOOLgA2ruQttif0jUP98i8NvY0rfkgPkmRgCS+laG0yKrItqg==', N'Ngô Đức An', '0937291576', N'Nam', NULL, '/images/avatar/anngoduc.jpg', 3, 1, '2026-08-26T19:46:59', NULL),
(58, 'nganphamhong', 'nganphamhong@gmail.com', 'AQAAAAIAAYagAAAAEHFNw3FZjNYUm4NNo/4peH3jTN8NtODOb/ErurT7jZrz8nAH5FU3VyU0d4EWnSVjug==', N'Phạm Hồng Ngân', '0766581292', N'Nữ', '1975-12-27', NULL, 3, 1, '2026-08-28T17:29:23', '2026-10-14T20:37:56'),
(59, 'khanglegia', 'khanglegia@outlook.com', 'AQAAAAIAAYagAAAAELx7eruA2uyo40Tu3u1VZWp7ltnJ+wvhuPOtQYEeuS+LUg7DLZzuMDlt3lgCUQVs3A==', N'Lê Gia Khang', '0781797496', N'Nam', '1978-06-11', NULL, 3, 1, '2026-08-31T07:03:06', '2026-10-03T13:44:42'),
(60, 'quyendinhngoc', 'quyendinhngoc@gmail.com', 'AQAAAAIAAYagAAAAEMOzvrzEg9RhjLLLnDtT2OP92Pp5h5dME1Q5rbq7z5pNnhL9roErCf2nuK2E34s+gg==', N'Đinh Ngọc Quyên', '0848310099', N'Nữ', '1990-07-13', NULL, 3, 1, '2026-09-04T14:20:34', '2026-09-24T15:48:54'),
(61, 'quanmaianh', 'quanmaianh@gmail.com', 'AQAAAAIAAYagAAAAEF0kfPNfmIw//1YdOYqOdvi5W4nKQTH+m4QutaICURSWPWQ+vxSgS9wZtn2u6dABjQ==', N'Mai Anh Quân', '0945662796', N'Nam', '1981-11-05', '/images/avatar/quanmaianh.jpg', 3, 1, '2026-09-07T18:19:04', '2026-10-12T18:08:20'),
(62, 'haiphamduc', 'haiphamduc@gmail.com', 'AQAAAAIAAYagAAAAEPegMJAqMfrIHHNb8bZqmB5ojqXJIQIrlQMkMTV+aaYJP/ZDvq0fD+91VrfMBrZagA==', N'Phạm Đức Hải', '0981208524', N'Nam', NULL, '/images/avatar/haiphamduc.jpg', 3, 1, '2026-09-07T20:17:10', NULL),
(63, 'datbuiminh', 'datbuiminh@outlook.com', 'AQAAAAIAAYagAAAAEBEE10ylO5cT0MhEyxqtqnNtbnW5CeHOLLvpD5S4Sg9ZN2xQ+qAqkA/kOW+1AjUQiw==', N'Bùi Minh Đạt', '0365834780', N'Nam', '1991-11-01', NULL, 3, 1, '2026-09-20T06:42:07', NULL),
(64, 'quanphamduc', 'quanphamduc@gmail.com', 'AQAAAAIAAYagAAAAELvsSMjpaWi0cz/y5EEHSFGhnaZqdikMPjjla1NuhlywmIYcGzUrxN0jQRTjZJXinw==', N'Phạm Đức Quân', '0396144380', N'Nam', '1970-01-28', NULL, 3, 1, '2026-09-24T15:21:18', '2026-09-29T00:11:02'),
(65, 'hatruongthi', 'hatruongthi@gmail.com', 'AQAAAAIAAYagAAAAEGzX/69rmNaHJ4F0MHMN60jHTY0UpaumMRxvPoaJGwD/eq63dGVXNwjm4jRw/YutTA==', N'Trương Thị Hà', '0867132640', N'Nữ', '1994-08-02', NULL, 3, 1, '2026-09-25T04:36:22', '2026-10-09T09:41:03'),
(66, 'yennguyenkim', 'yennguyenkim@gmail.com', 'AQAAAAIAAYagAAAAEAoNtYCr7xFE0hZSiZNMHrpcsZT5u1ocaYDggMpNHxRxRZIzJC/gKH8QqwgiiV7DUg==', N'Nguyễn Kim Yến', '0916669074', N'Nữ', '2003-02-14', NULL, 3, 1, '2026-09-29T18:38:51', '2026-10-06T05:25:01');
SET IDENTITY_INSERT TaiKhoan OFF;
GO

/* ---- 5.3 DiaChi: Sổ địa chỉ giao hàng của khách (mỗi khách 1-3 địa chỉ, đúng 1 địa chỉ mặc định) - 100 dòng ---- */
SET IDENTITY_INSERT DiaChi ON;
INSERT INTO DiaChi (MaDiaChi, MaTaiKhoan, TenNguoiNhan, SoDienThoai, DiaChiChiTiet, PhuongXa, TinhThanh, LaMacDinh) VALUES
(1, 7, N'Đặng Thu Trang', '0812271781', N'352 Pasteur', N'Phường Ninh Kiều', N'TP. Cần Thơ', 1),
(2, 7, N'Đỗ Tuấn Hiếu', '0346699615', N'82/19 Hẻm 241 Lý Thường Kiệt', N'Phường Cái Răng', N'TP. Cần Thơ', 0),
(3, 8, N'Hoàng Ngọc Thảo', '0960143417', N'43/23 Hẻm 260 Hai Bà Trưng', N'Phường Nha Trang', N'Khánh Hòa', 1),
(4, 8, N'Hoàng Ngọc Thảo', '0960143417', N'Tầng 7, Tòa nhà văn phòng, 44 Phan Đình Phùng', N'Phường Nha Trang', N'Khánh Hòa', 0),
(5, 9, N'Võ Hữu Nhân', '0842437407', N'20/21 Hẻm 173 Cách Mạng Tháng Tám', N'Phường Bình Thủy', N'TP. Cần Thơ', 1),
(6, 10, N'Dương Hoàng Cường', '0946403995', N'276 Mậu Thân', N'Phường Ninh Kiều', N'TP. Cần Thơ', 1),
(7, 10, N'Lý Văn Vy', '0356810175', N'Tầng 17, Tòa nhà văn phòng, 192 Nguyễn Trãi', N'Phường Rạch Giá', N'An Giang', 0),
(8, 10, N'Dương Hoàng Cường', '0946403995', N'57/1 Hẻm 101 Hùng Vương', N'Phường Cái Khế', N'TP. Cần Thơ', 0),
(9, 11, N'Đinh Minh Thịnh', '0813243791', N'391 30 Tháng 4', N'Phường Sơn Trà', N'TP. Đà Nẵng', 1),
(10, 11, N'Đinh Minh Thịnh', '0813243791', N'Tầng 6, Tòa nhà văn phòng, 15 Võ Văn Kiệt', N'Phường Cái Khế', N'TP. Cần Thơ', 0),
(11, 12, N'Đinh Thu Trang', '0978665167', N'132 Trần Phú', N'Phường Biên Hòa', N'Đồng Nai', 1),
(12, 13, N'Dương Bảo Hương', '0828427088', N'119/13 Hẻm 139 Pasteur', N'Phường Hải Châu', N'TP. Đà Nẵng', 1),
(13, 13, N'Dương Bảo Hương', '0828427088', N'Tầng 15, Tòa nhà văn phòng, 103 Quang Trung', N'Phường Thanh Khê', N'TP. Đà Nẵng', 0),
(14, 14, N'Nguyễn Thành Dũng', '0362774786', N'100/2 Hẻm 198 Trần Phú', N'Phường Đống Đa', N'Hà Nội', 1),
(15, 15, N'Ngô Thị Hương', '0913341093', N'48/12 Hẻm 161 3 Tháng 2', N'Phường Bến Thành', N'TP. Hồ Chí Minh', 1),
(16, 15, N'Ngô Thị Hương', '0913341093', N'Tầng 3, Tòa nhà văn phòng, 60 Hai Bà Trưng', N'Phường Phú Nhuận', N'TP. Hồ Chí Minh', 0),
(17, 16, N'Võ Văn Sơn', '0776184594', N'389 Phan Đình Phùng', N'Phường Long Xuyên', N'An Giang', 1),
(18, 16, N'Lâm Gia Lộc', '0845589642', N'Tầng 14, Tòa nhà văn phòng, 102 Nguyễn Huệ', N'Phường Rạch Giá', N'An Giang', 0),
(19, 17, N'Vũ Đức Nhân', '0778709841', N'103 Cách Mạng Tháng Tám', N'Phường An Bình', N'TP. Cần Thơ', 1),
(20, 18, N'Võ Gia Vinh', '0889897707', N'17/15 Hẻm 173 Nguyễn Thị Minh Khai', N'Phường Đống Đa', N'Hà Nội', 1),
(21, 18, N'Huỳnh Tuấn Tiên', '0778007325', N'Tầng 6, Tòa nhà văn phòng, 12 Hùng Vương', N'Phường Đống Đa', N'Hà Nội', 0),
(22, 19, N'Vũ Anh Quân', '0961746671', N'449 Nguyễn Thị Minh Khai', N'Phường Gò Vấp', N'TP. Hồ Chí Minh', 1),
(23, 19, N'Hoàng Ngọc Thắng', '0327385276', N'230 Nguyễn Huệ', N'Phường Tân Sơn Nhất', N'TP. Hồ Chí Minh', 0),
(24, 19, N'Vũ Anh Quân', '0961746671', N'19 Nguyễn Huệ', N'Phường Sơn Trà', N'TP. Đà Nẵng', 0),
(25, 20, N'Trần Thị Tiên', '0906581266', N'370 Nguyễn Trãi', N'Phường Sơn Trà', N'TP. Đà Nẵng', 1),
(26, 21, N'Trương Thị Nga', '0988788525', N'101 3 Tháng 2', N'Phường Gò Vấp', N'TP. Hồ Chí Minh', 1),
(27, 21, N'Trương Thị Nga', '0988788525', N'34/21 Hẻm 107 Lê Lợi', N'Phường Bắc Nha Trang', N'Khánh Hòa', 0),
(28, 22, N'Đỗ Kim Ngân', '0332105341', N'449 Hùng Vương', N'Phường Bàn Cờ', N'TP. Hồ Chí Minh', 1),
(29, 22, N'Dương Văn Khang', '0987795249', N'Tầng 19, Tòa nhà văn phòng, 172 3 Tháng 2', N'Phường Bàn Cờ', N'TP. Hồ Chí Minh', 0),
(30, 23, N'Hoàng Minh Thịnh', '0358485484', N'100 Phan Đình Phùng', N'Phường An Bình', N'TP. Cần Thơ', 1),
(31, 23, N'Võ Đức Nhi', '0390005581', N'Tầng 6, Tòa nhà văn phòng, 87 Lý Thường Kiệt', N'Phường Long Biên', N'Hà Nội', 0),
(32, 23, N'Ngô Tuấn Lan', '0322728792', N'96 30 Tháng 4', N'Phường Đống Đa', N'Hà Nội', 0),
(33, 24, N'Phan Hồng Giang', '0326196013', N'45/9 Hẻm 242 Nguyễn Trãi', N'Phường Long Biên', N'Hà Nội', 1),
(34, 25, N'Phan Hữu Đạt', '0798453026', N'32 Hai Bà Trưng', N'Phường Sơn Trà', N'TP. Đà Nẵng', 1),
(35, 26, N'Phạm Bảo Phương', '0938549068', N'355 Lê Duẩn', N'Phường Hồng Bàng', N'TP. Hải Phòng', 1),
(36, 27, N'Hồ Phương Ngân', '0975453555', N'265 Lý Thường Kiệt', N'Phường Tân Định', N'TP. Hồ Chí Minh', 1),
(37, 27, N'Ngô Anh My', '0772695283', N'Tầng 9, Tòa nhà văn phòng, 69 Lê Duẩn', N'Phường Bắc Nha Trang', N'Khánh Hòa', 0),
(38, 28, N'Phạm Thu Xuân', '0912234541', N'412 Nguyễn Trãi', N'Phường Hoàn Kiếm', N'Hà Nội', 1),
(39, 29, N'Trương Quốc Thắng', '0392213665', N'357 Pasteur', N'Phường Thanh Khê', N'TP. Đà Nẵng', 1),
(40, 30, N'Đỗ Hoàng Vinh', '0839606584', N'231 Trần Hưng Đạo', N'Phường Hai Bà Trưng', N'Hà Nội', 1);
INSERT INTO DiaChi (MaDiaChi, MaTaiKhoan, TenNguoiNhan, SoDienThoai, DiaChiChiTiet, PhuongXa, TinhThanh, LaMacDinh) VALUES
(41, 31, N'Lý Kim Châu', '0916364906', N'142 Nguyễn Trãi', N'Phường Thanh Xuân', N'Hà Nội', 1),
(42, 31, N'Hồ Thu Chi', '0796044102', N'Tầng 6, Tòa nhà văn phòng, 89 Nguyễn Thị Minh Khai', N'Phường Cầu Giấy', N'Hà Nội', 0),
(43, 31, N'Lý Kim Châu', '0916364906', N'311 30 Tháng 4', N'Phường Đống Đa', N'Hà Nội', 0),
(44, 32, N'Phan Hoàng Dũng', '0779547578', N'379 Trần Hưng Đạo', N'Phường Hoàn Kiếm', N'Hà Nội', 1),
(45, 33, N'Vũ Bảo Nhi', '0821218687', N'55/37 Hẻm 27 Nguyễn Văn Cừ', N'Phường Biên Hòa', N'Đồng Nai', 1),
(46, 33, N'Hoàng Thu Nhân', '0904241494', N'188 Nguyễn Huệ', N'Phường Long Xuyên', N'An Giang', 0),
(47, 34, N'Hồ Minh Bình', '0899700746', N'152 Hai Bà Trưng', N'Phường Long Châu', N'Vĩnh Long', 1),
(48, 34, N'Bùi Gia Hân', '0327118168', N'Tầng 13, Tòa nhà văn phòng, 82 Nguyễn Văn Cừ', N'Phường Long Châu', N'Vĩnh Long', 0),
(49, 35, N'Nguyễn Tuấn Đạt', '0963671427', N'178 Võ Văn Kiệt', N'Phường Long Biên', N'Hà Nội', 1),
(50, 35, N'Đỗ Văn Anh', '0788336721', N'Tầng 11, Tòa nhà văn phòng, 164 Nguyễn Thị Minh Khai', N'Phường Cầu Giấy', N'Hà Nội', 0),
(51, 36, N'Nguyễn Thành Kiệt', '0840255257', N'282 Nguyễn Văn Cừ', N'Phường Hải Châu', N'TP. Đà Nẵng', 1),
(52, 36, N'Nguyễn Thành Kiệt', '0840255257', N'89 Cách Mạng Tháng Tám', N'Phường Sơn Trà', N'TP. Đà Nẵng', 0),
(53, 37, N'Nguyễn Thanh Mai', '0370401866', N'16 Pasteur', N'Phường Long Châu', N'Vĩnh Long', 1),
(54, 37, N'Nguyễn Thanh Mai', '0370401866', N'59/29 Hẻm 293 Hai Bà Trưng', N'Phường Long Châu', N'Vĩnh Long', 0),
(55, 37, N'Nguyễn Thanh Mai', '0370401866', N'61 Lê Lợi', N'Phường Long Châu', N'Vĩnh Long', 0),
(56, 38, N'Hồ Thị Lan', '0792130335', N'17/23 Hẻm 49 Lý Thường Kiệt', N'Phường Thanh Xuân', N'Hà Nội', 1),
(57, 39, N'Đinh Quốc Kiệt', '0831196470', N'399 Lê Duẩn', N'Phường Long Xuyên', N'An Giang', 1),
(58, 40, N'Lê Ngọc Châu', '0827810428', N'66 Cách Mạng Tháng Tám', N'Phường Long Xuyên', N'An Giang', 1),
(59, 41, N'Đinh Thành Bình', '0827631746', N'116 Nguyễn Trãi', N'Phường Gia Định', N'TP. Hồ Chí Minh', 1),
(60, 41, N'Đinh Thành Bình', '0827631746', N'Tầng 4, Tòa nhà văn phòng, 21 Lê Lợi', N'Phường Gò Vấp', N'TP. Hồ Chí Minh', 0),
(61, 42, N'Trương Hồng Châu', '0868913286', N'100 Cách Mạng Tháng Tám', N'Phường Hai Bà Trưng', N'Hà Nội', 1),
(62, 43, N'Đỗ Mỹ Phương', '0863254992', N'243 Nguyễn Thị Minh Khai', N'Phường Chợ Lớn', N'TP. Hồ Chí Minh', 1),
(63, 43, N'Bùi Văn Thắng', '0893444229', N'Tầng 13, Tòa nhà văn phòng, 186 Lý Thường Kiệt', N'Phường Gò Vấp', N'TP. Hồ Chí Minh', 0),
(64, 44, N'Trần Đức Trí', '0768400816', N'197 Trần Hưng Đạo', N'Phường Bến Thành', N'TP. Hồ Chí Minh', 1),
(65, 44, N'Trần Đức Trí', '0768400816', N'Tầng 10, Tòa nhà văn phòng, 188 Nguyễn Huệ', N'Phường Long Xuyên', N'An Giang', 0),
(66, 45, N'Đặng Kim Mai', '0797339632', N'66/38 Hẻm 77 Trần Phú', N'Phường Hải Châu', N'TP. Đà Nẵng', 1),
(67, 46, N'Vũ Thị Thảo', '0815881300', N'87/38 Hẻm 165 Hùng Vương', N'Phường Tân Định', N'TP. Hồ Chí Minh', 1),
(68, 46, N'Hoàng Thu Xuân', '0827881107', N'105/24 Hẻm 190 Lý Thường Kiệt', N'Phường Bắc Nha Trang', N'Khánh Hòa', 0),
(69, 47, N'Dương Gia Khang', '0973263010', N'300 Lý Thường Kiệt', N'Phường Phú Nhuận', N'TP. Hồ Chí Minh', 1),
(70, 47, N'Dương Gia Khang', '0973263010', N'Tầng 11, Tòa nhà văn phòng, 154 Hùng Vương', N'Phường Hải Châu', N'TP. Đà Nẵng', 0),
(71, 48, N'Ngô Hữu An', '0833223966', N'210 Võ Văn Kiệt', N'Phường Sơn Trà', N'TP. Đà Nẵng', 1),
(72, 48, N'Ngô Hữu An', '0833223966', N'91 Nguyễn Huệ', N'Phường Hải Châu', N'TP. Đà Nẵng', 0),
(73, 48, N'Ngô Hữu An', '0833223966', N'5 Võ Văn Kiệt', N'Phường Hải Châu', N'TP. Đà Nẵng', 0),
(74, 49, N'Phạm Thu Châu', '0896069201', N'40 Nguyễn Thị Minh Khai', N'Phường Bình Thủy', N'TP. Cần Thơ', 1),
(75, 50, N'Bùi Thanh Xuân', '0789371820', N'116/5 Hẻm 278 Quang Trung', N'Phường Bình Thạnh', N'TP. Hồ Chí Minh', 1),
(76, 50, N'Bùi Thanh Xuân', '0789371820', N'Tầng 13, Tòa nhà văn phòng, 110 Hai Bà Trưng', N'Phường Tân Sơn Nhất', N'TP. Hồ Chí Minh', 0),
(77, 51, N'Lê Văn Nhân', '0774320775', N'191 Pasteur', N'Phường Hoàn Kiếm', N'Hà Nội', 1),
(78, 52, N'Võ Quốc Tài', '0778200384', N'103/11 Hẻm 125 Võ Văn Kiệt', N'Phường Biên Hòa', N'Đồng Nai', 1),
(79, 53, N'Dương Văn Thắng', '0784511405', N'143 Hai Bà Trưng', N'Phường An Bình', N'TP. Cần Thơ', 1),
(80, 54, N'Đỗ Bảo Xuân', '0856257781', N'339 Lê Lợi', N'Phường Hồng Bàng', N'TP. Hải Phòng', 1);
INSERT INTO DiaChi (MaDiaChi, MaTaiKhoan, TenNguoiNhan, SoDienThoai, DiaChiChiTiet, PhuongXa, TinhThanh, LaMacDinh) VALUES
(81, 54, N'Trần Phương Khang', '0767043952', N'Tầng 4, Tòa nhà văn phòng, 57 30 Tháng 4', N'Phường Tân Phú', N'TP. Hồ Chí Minh', 0),
(82, 54, N'Đỗ Bảo Xuân', '0856257781', N'299 Nguyễn Huệ', N'Phường Tân An', N'TP. Cần Thơ', 0),
(83, 55, N'Ngô Thành Nam', '0891618226', N'17 Quang Trung', N'Phường Long Biên', N'Hà Nội', 1),
(84, 55, N'Ngô Thành Nam', '0891618226', N'Tầng 19, Tòa nhà văn phòng, 99 Trần Phú', N'Phường Tây Hồ', N'Hà Nội', 0),
(85, 56, N'Trương Kim Anh', '0353555824', N'319 Trần Hưng Đạo', N'Phường Biên Hòa', N'Đồng Nai', 1),
(86, 57, N'Ngô Đức An', '0937291576', N'42/38 Hẻm 129 Lý Thường Kiệt', N'Phường Hồng Bàng', N'TP. Hải Phòng', 1),
(87, 58, N'Phạm Hồng Ngân', '0766581292', N'107/26 Hẻm 193 Trần Phú', N'Phường Lê Chân', N'TP. Hải Phòng', 1),
(88, 59, N'Lê Gia Khang', '0781797496', N'42/20 Hẻm 232 Hùng Vương', N'Phường Sài Gòn', N'TP. Hồ Chí Minh', 1),
(89, 60, N'Đinh Ngọc Quyên', '0848310099', N'60 Nguyễn Văn Cừ', N'Phường Nha Trang', N'Khánh Hòa', 1),
(90, 60, N'Đinh Ngọc Quyên', '0848310099', N'193 Điện Biên Phủ', N'Phường Nha Trang', N'Khánh Hòa', 0),
(91, 61, N'Mai Anh Quân', '0945662796', N'17 Nguyễn Văn Cừ', N'Phường Bến Tre', N'Vĩnh Long', 1),
(92, 61, N'Mai Anh Quân', '0945662796', N'Tầng 15, Tòa nhà văn phòng, 192 Hai Bà Trưng', N'Phường Phú Nhuận', N'TP. Hồ Chí Minh', 0),
(93, 62, N'Phạm Đức Hải', '0981208524', N'262 Nguyễn Huệ', N'Phường Sơn Trà', N'TP. Đà Nẵng', 1),
(94, 62, N'Nguyễn Tuấn Phúc', '0915650070', N'Tầng 5, Tòa nhà văn phòng, 155 Pasteur', N'Phường Tây Hồ', N'Hà Nội', 0),
(95, 63, N'Bùi Minh Đạt', '0365834780', N'264 Nguyễn Thị Minh Khai', N'Phường Hoàn Kiếm', N'Hà Nội', 1),
(96, 63, N'Bùi Minh Đạt', '0365834780', N'168 Trần Phú', N'Phường Cầu Giấy', N'Hà Nội', 0),
(97, 64, N'Phạm Đức Quân', '0396144380', N'428 Lê Lợi', N'Phường Gò Vấp', N'TP. Hồ Chí Minh', 1),
(98, 65, N'Trương Thị Hà', '0867132640', N'184 Nguyễn Thị Minh Khai', N'Phường Tân An', N'TP. Cần Thơ', 1),
(99, 66, N'Nguyễn Kim Yến', '0916669074', N'106/31 Hẻm 238 Phan Đình Phùng', N'Phường Tân Định', N'TP. Hồ Chí Minh', 1),
(100, 66, N'Nguyễn Kim Yến', '0916669074', N'261 Hai Bà Trưng', N'Phường Phú Xuân', N'TP. Huế', 0);
SET IDENTITY_INSERT DiaChi OFF;
GO

/* ---- 5.4 LoaiSanPham: Loại sản phẩm - 14 dòng ---- */
SET IDENTITY_INSERT LoaiSanPham ON;
INSERT INTO LoaiSanPham (MaLoai, TenLoai, DuongDan, MoTa, HinhAnh, ThuTuHienThi, TrangThai) VALUES
(1, N'Tủ lạnh', 'tu-lanh', N'Tủ lạnh ngăn đá trên, ngăn đá dưới, side by side, multi door', '/images/loai/tu-lanh.png', 1, 1),
(2, N'Máy giặt', 'may-giat', N'Máy giặt cửa trên, cửa trước và máy giặt sấy', '/images/loai/may-giat.png', 2, 1),
(3, N'Điều hòa', 'dieu-hoa', N'Điều hòa một chiều, hai chiều, công nghệ Inverter tiết kiệm điện', '/images/loai/dieu-hoa.png', 3, 1),
(4, N'Tivi', 'tivi', N'Smart Tivi, Google Tivi, Tivi 4K, OLED, Mini LED', '/images/loai/tivi.png', 4, 1),
(5, N'Nồi cơm điện', 'noi-com-dien', N'Nồi cơm điện cơ, điện tử, cao tần', '/images/loai/noi-com-dien.png', 5, 1),
(6, N'Nồi chiên không dầu', 'noi-chien-khong-dau', N'Nồi chiên không dầu dạng giỏ, dạng lò', '/images/loai/noi-chien-khong-dau.png', 6, 1),
(7, N'Lò vi sóng', 'lo-vi-song', N'Lò vi sóng cơ, điện tử, có nướng', '/images/loai/lo-vi-song.png', 7, 1),
(8, N'Bếp điện từ', 'bep-dien-tu', N'Bếp từ đơn, bếp từ đôi, bếp điện từ kết hợp', '/images/loai/bep-dien-tu.png', 8, 1),
(9, N'Máy lọc nước', 'may-loc-nuoc', N'Máy lọc nước RO, Hydrogen, nóng lạnh', '/images/loai/may-loc-nuoc.png', 9, 1),
(10, N'Máy lọc không khí', 'may-loc-khong-khi', N'Máy lọc không khí, khử mùi, bắt muỗi', '/images/loai/may-loc-khong-khi.png', 10, 1),
(11, N'Quạt điện', 'quat-dien', N'Quạt đứng, quạt treo tường, quạt điều hòa', '/images/loai/quat-dien.png', 11, 1),
(12, N'Máy hút bụi', 'may-hut-bui', N'Máy hút bụi có dây, không dây, robot hút bụi', '/images/loai/may-hut-bui.png', 12, 1),
(13, N'Bình nóng lạnh', 'binh-nong-lanh', N'Bình nóng lạnh gián tiếp, trực tiếp', '/images/loai/binh-nong-lanh.png', 13, 1),
(14, N'Máy xay sinh tố', 'may-xay-sinh-to', N'Máy xay sinh tố, máy xay đa năng', '/images/loai/may-xay-sinh-to.png', 14, 1);
SET IDENTITY_INSERT LoaiSanPham OFF;
GO

/* ---- 5.5 ThuongHieu: Thương hiệu - 17 dòng ---- */
SET IDENTITY_INSERT ThuongHieu ON;
INSERT INTO ThuongHieu (MaThuongHieu, TenThuongHieu, DuongDan, QuocGia, Logo, MoTa, TrangThai) VALUES
(1, N'Samsung', 'samsung', N'Hàn Quốc', '/images/thuong-hieu/samsung.png', N'Tập đoàn điện tử hàng đầu Hàn Quốc', 1),
(2, N'LG', 'lg', N'Hàn Quốc', '/images/thuong-hieu/lg.png', N'Thương hiệu điện tử, điện lạnh Hàn Quốc', 1),
(3, N'Panasonic', 'panasonic', N'Nhật Bản', '/images/thuong-hieu/panasonic.png', N'Thương hiệu điện gia dụng Nhật Bản', 1),
(4, N'Sony', 'sony', N'Nhật Bản', '/images/thuong-hieu/sony.png', N'Thương hiệu nghe nhìn Nhật Bản', 1),
(5, N'Toshiba', 'toshiba', N'Nhật Bản', '/images/thuong-hieu/toshiba.png', N'Thương hiệu điện gia dụng Nhật Bản', 1),
(6, N'Sharp', 'sharp', N'Nhật Bản', '/images/thuong-hieu/sharp.png', N'Thương hiệu điện tử Nhật Bản', 1),
(7, N'Daikin', 'daikin', N'Nhật Bản', '/images/thuong-hieu/daikin.png', N'Chuyên gia điều hòa không khí', 1),
(8, N'Hitachi', 'hitachi', N'Nhật Bản', '/images/thuong-hieu/hitachi.png', N'Thương hiệu điện lạnh Nhật Bản', 1),
(9, N'Electrolux', 'electrolux', N'Thụy Điển', '/images/thuong-hieu/electrolux.png', N'Thương hiệu gia dụng Thụy Điển', 1),
(10, N'Philips', 'philips', N'Hà Lan', '/images/thuong-hieu/philips.png', N'Thương hiệu gia dụng và chăm sóc cá nhân Hà Lan', 1),
(11, N'Xiaomi', 'xiaomi', N'Trung Quốc', '/images/thuong-hieu/xiaomi.png', N'Hệ sinh thái thiết bị thông minh', 1),
(12, N'Sunhouse', 'sunhouse', N'Việt Nam', '/images/thuong-hieu/sunhouse.png', N'Thương hiệu gia dụng Việt Nam', 1),
(13, N'Kangaroo', 'kangaroo', N'Việt Nam', '/images/thuong-hieu/kangaroo.png', N'Thương hiệu máy lọc nước và gia dụng Việt Nam', 1),
(14, N'Karofi', 'karofi', N'Việt Nam', '/images/thuong-hieu/karofi.png', N'Thương hiệu máy lọc nước Việt Nam', 1),
(15, N'Ariston', 'ariston', N'Ý', '/images/thuong-hieu/ariston.png', N'Thương hiệu bình nóng lạnh Ý', 1),
(16, N'Tefal', 'tefal', N'Pháp', '/images/thuong-hieu/tefal.png', N'Thương hiệu đồ gia dụng nhà bếp Pháp', 1),
(17, N'Casper', 'casper', N'Thái Lan', '/images/thuong-hieu/casper.png', N'Thương hiệu điện tử điện lạnh Thái Lan', 1);
SET IDENTITY_INSERT ThuongHieu OFF;
GO

/* ---- 5.6 SanPham: Sản phẩm (SoLuongTon = tổng nhập - tổng bán của các đơn chưa hủy) - 79 dòng ---- */
SET IDENTITY_INSERT SanPham ON;
INSERT INTO SanPham (MaSanPham, MaSKU, TenSanPham, DuongDan, MaLoai, MaThuongHieu, GiaBan, GiaKhuyenMai, SoLuongTon, BaoHanhThang, XuatXu, MoTaNgan, MoTaChiTiet, ThongSoKyThuat, LuotXem, NoiBat, TrangThai, NgayTao, NgayCapNhat) VALUES
(1, 'RT22M4032BY-SV', N'Tủ lạnh Samsung Inverter 236 lít RT22M4032BY/SV', 'tu-lanh-samsung-inverter-236-lit-rt22m4032by-sv', 1, 1, 6990000, 6290000, 34, 24, N'Việt Nam', N'Tủ lạnh Samsung Inverter 236 lít RT22M4032BY/SV - giữ thực phẩm tươi ngon lâu hơn, vận hành êm và tiết kiệm điện.', N'Tủ lạnh Samsung Inverter 236 lít RT22M4032BY/SV chính hãng Samsung, sản xuất tại Việt Nam. Sản phẩm giữ thực phẩm tươi ngon lâu hơn, vận hành êm và tiết kiệm điện. Bảo hành chính hãng 24 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Dung tích tổng": "236 lít", "Kiểu tủ": "Ngăn đá trên", "Công nghệ": "Digital Inverter", "Số cánh": "2", "Thương hiệu": "Samsung", "Xuất xứ": "Việt Nam", "Bảo hành": "24 tháng"}', 452, 0, 1, '2025-09-30T16:22:57', '2026-08-03T09:16:27'),
(2, 'GN-D332BL', N'Tủ lạnh LG Inverter 335 lít GN-D332BL', 'tu-lanh-lg-inverter-335-lit-gn-d332bl', 1, 2, 10490000, 9390000, 24, 24, N'Indonesia', N'Tủ lạnh LG Inverter 335 lít GN-D332BL - giữ thực phẩm tươi ngon lâu hơn, vận hành êm và tiết kiệm điện.', N'Tủ lạnh LG Inverter 335 lít GN-D332BL chính hãng LG, sản xuất tại Indonesia. Sản phẩm giữ thực phẩm tươi ngon lâu hơn, vận hành êm và tiết kiệm điện. Bảo hành chính hãng 24 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Dung tích tổng": "335 lít", "Kiểu tủ": "Ngăn đá trên", "Công nghệ": "Smart Inverter", "Số cánh": "2", "Thương hiệu": "LG", "Xuất xứ": "Indonesia", "Bảo hành": "24 tháng"}', 3018, 0, 1, '2025-10-02T00:13:01', '2026-10-19T12:43:52'),
(3, 'NR-TV301VGMV', N'Tủ lạnh Panasonic Inverter 268 lít NR-TV301VGMV', 'tu-lanh-panasonic-inverter-268-lit-nr-tv301vgmv', 1, 3, 12990000, 11490000, 2, 24, N'Việt Nam', N'Tủ lạnh Panasonic Inverter 268 lít NR-TV301VGMV - giữ thực phẩm tươi ngon lâu hơn, vận hành êm và tiết kiệm điện.', N'Tủ lạnh Panasonic Inverter 268 lít NR-TV301VGMV chính hãng Panasonic, sản xuất tại Việt Nam. Sản phẩm giữ thực phẩm tươi ngon lâu hơn, vận hành êm và tiết kiệm điện. Bảo hành chính hãng 24 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Dung tích tổng": "268 lít", "Kiểu tủ": "Ngăn đá dưới", "Công nghệ": "Inverter, kháng khuẩn Ag Clean", "Số cánh": "2", "Thương hiệu": "Panasonic", "Xuất xứ": "Việt Nam", "Bảo hành": "24 tháng"}', 1328, 1, 1, '2025-10-14T12:22:41', '2026-10-19T17:32:37'),
(4, 'GR-RT234WE-PMV', N'Tủ lạnh Toshiba Inverter 180 lít GR-RT234WE-PMV', 'tu-lanh-toshiba-inverter-180-lit-gr-rt234we-pmv', 1, 5, 5490000, NULL, 0, 24, N'Thái Lan', N'Tủ lạnh Toshiba Inverter 180 lít GR-RT234WE-PMV - giữ thực phẩm tươi ngon lâu hơn, vận hành êm và tiết kiệm điện.', N'Tủ lạnh Toshiba Inverter 180 lít GR-RT234WE-PMV chính hãng Toshiba, sản xuất tại Thái Lan. Sản phẩm giữ thực phẩm tươi ngon lâu hơn, vận hành êm và tiết kiệm điện. Bảo hành chính hãng 24 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Dung tích tổng": "180 lít", "Kiểu tủ": "Ngăn đá trên", "Công nghệ": "Origin Inverter", "Số cánh": "2", "Thương hiệu": "Toshiba", "Xuất xứ": "Thái Lan", "Bảo hành": "24 tháng"}', 1579, 0, 0, '2025-09-24T23:29:34', '2026-04-21T21:25:04'),
(5, 'R-FVY480PGV0', N'Tủ lạnh Hitachi Inverter 349 lít R-FVY480PGV0', 'tu-lanh-hitachi-inverter-349-lit-r-fvy480pgv0', 1, 8, 14990000, 13790000, 21, 24, N'Thái Lan', N'Tủ lạnh Hitachi Inverter 349 lít R-FVY480PGV0 - giữ thực phẩm tươi ngon lâu hơn, vận hành êm và tiết kiệm điện.', N'Tủ lạnh Hitachi Inverter 349 lít R-FVY480PGV0 chính hãng Hitachi, sản xuất tại Thái Lan. Sản phẩm giữ thực phẩm tươi ngon lâu hơn, vận hành êm và tiết kiệm điện. Bảo hành chính hãng 24 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Dung tích tổng": "349 lít", "Kiểu tủ": "Ngăn đá trên", "Công nghệ": "Inverter Dual Fan", "Số cánh": "2", "Thương hiệu": "Hitachi", "Xuất xứ": "Thái Lan", "Bảo hành": "24 tháng"}', 5402, 0, 1, '2025-09-30T07:36:14', '2026-10-04T18:34:30'),
(6, 'RS62R5001B4-SV', N'Tủ lạnh Samsung Side by Side Inverter 655 lít RS62R5001B4/SV', 'tu-lanh-samsung-side-by-side-inverter-655-lit-rs62r5001b4-sv', 1, 1, 21990000, 18990000, 0, 24, N'Thái Lan', N'Tủ lạnh Samsung Side by Side Inverter 655 lít RS62R5001B4/SV - giữ thực phẩm tươi ngon lâu hơn, vận hành êm và tiết kiệm điện.', N'Tủ lạnh Samsung Side by Side Inverter 655 lít RS62R5001B4/SV chính hãng Samsung, sản xuất tại Thái Lan. Sản phẩm giữ thực phẩm tươi ngon lâu hơn, vận hành êm và tiết kiệm điện. Bảo hành chính hãng 24 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Dung tích tổng": "655 lít", "Kiểu tủ": "Side by side", "Công nghệ": "Digital Inverter, All-around Cooling", "Số cánh": "2", "Thương hiệu": "Samsung", "Xuất xứ": "Thái Lan", "Bảo hành": "24 tháng"}', 5706, 0, 1, '2025-10-14T18:41:43', '2026-07-21T10:54:24'),
(7, 'ETB3460K-H', N'Tủ lạnh Electrolux Inverter 312 lít ETB3460K-H', 'tu-lanh-electrolux-inverter-312-lit-etb3460k-h', 1, 9, 9990000, NULL, 15, 24, N'Thái Lan', N'Tủ lạnh Electrolux Inverter 312 lít ETB3460K-H - giữ thực phẩm tươi ngon lâu hơn, vận hành êm và tiết kiệm điện.', N'Tủ lạnh Electrolux Inverter 312 lít ETB3460K-H chính hãng Electrolux, sản xuất tại Thái Lan. Sản phẩm giữ thực phẩm tươi ngon lâu hơn, vận hành êm và tiết kiệm điện. Bảo hành chính hãng 24 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Dung tích tổng": "312 lít", "Kiểu tủ": "Ngăn đá trên", "Công nghệ": "Inverter NutriFresh", "Số cánh": "2", "Thương hiệu": "Electrolux", "Xuất xứ": "Thái Lan", "Bảo hành": "24 tháng"}', 5060, 1, 1, '2025-10-10T10:28:34', '2026-02-15T10:08:54'),
(8, 'FV1410S4P', N'Máy giặt LG AI DD Inverter 10 kg FV1410S4P', 'may-giat-lg-ai-dd-inverter-10-kg-fv1410s4p', 2, 2, 11990000, 9990000, 24, 24, N'Việt Nam', N'Máy giặt LG AI DD Inverter 10 kg FV1410S4P - giặt sạch sâu, bảo vệ sợi vải và tiết kiệm nước, điện.', N'Máy giặt LG AI DD Inverter 10 kg FV1410S4P chính hãng LG, sản xuất tại Việt Nam. Sản phẩm giặt sạch sâu, bảo vệ sợi vải và tiết kiệm nước, điện. Bảo hành chính hãng 24 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Khối lượng giặt": "10 kg", "Loại máy": "Cửa trước", "Động cơ": "AI DD Inverter", "Tốc độ quay vắt": "1400 vòng/phút", "Thương hiệu": "LG", "Xuất xứ": "Việt Nam", "Bảo hành": "24 tháng"}', 4004, 0, 1, '2025-10-11T15:07:29', '2026-10-18T11:50:49'),
(9, 'WW90T634DLE-SV', N'Máy giặt Samsung Inverter 9 kg WW90T634DLE/SV', 'may-giat-samsung-inverter-9-kg-ww90t634dle-sv', 2, 1, 10990000, 8990000, 37, 24, N'Việt Nam', N'Máy giặt Samsung Inverter 9 kg WW90T634DLE/SV - giặt sạch sâu, bảo vệ sợi vải và tiết kiệm nước, điện.', N'Máy giặt Samsung Inverter 9 kg WW90T634DLE/SV chính hãng Samsung, sản xuất tại Việt Nam. Sản phẩm giặt sạch sâu, bảo vệ sợi vải và tiết kiệm nước, điện. Bảo hành chính hãng 24 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Khối lượng giặt": "9 kg", "Loại máy": "Cửa trước", "Động cơ": "Digital Inverter", "Tốc độ quay vắt": "1400 vòng/phút", "Thương hiệu": "Samsung", "Xuất xứ": "Việt Nam", "Bảo hành": "24 tháng"}', 4427, 0, 1, '2025-09-26T08:00:15', '2026-10-19T20:03:01'),
(10, 'NA-F90A9DRV', N'Máy giặt Panasonic 9 kg NA-F90A9DRV', 'may-giat-panasonic-9-kg-na-f90a9drv', 2, 3, 6490000, 5890000, 17, 24, N'Việt Nam', N'Máy giặt Panasonic 9 kg NA-F90A9DRV - giặt sạch sâu, bảo vệ sợi vải và tiết kiệm nước, điện.', N'Máy giặt Panasonic 9 kg NA-F90A9DRV chính hãng Panasonic, sản xuất tại Việt Nam. Sản phẩm giặt sạch sâu, bảo vệ sợi vải và tiết kiệm nước, điện. Bảo hành chính hãng 24 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Khối lượng giặt": "9 kg", "Loại máy": "Cửa trên", "Động cơ": "Truyền động dây curoa", "Tốc độ quay vắt": "700 vòng/phút", "Thương hiệu": "Panasonic", "Xuất xứ": "Việt Nam", "Bảo hành": "24 tháng"}', 1090, 0, 1, '2025-09-25T04:17:36', '2026-09-08T21:48:58');
INSERT INTO SanPham (MaSanPham, MaSKU, TenSanPham, DuongDan, MaLoai, MaThuongHieu, GiaBan, GiaKhuyenMai, SoLuongTon, BaoHanhThang, XuatXu, MoTaNgan, MoTaChiTiet, ThongSoKyThuat, LuotXem, NoiBat, TrangThai, NgayTao, NgayCapNhat) VALUES
(11, 'AW-DUM1150HV', N'Máy giặt Toshiba Inverter 10.5 kg AW-DUM1150HV', 'may-giat-toshiba-inverter-10-5-kg-aw-dum1150hv', 2, 5, 8290000, NULL, 18, 24, N'Thái Lan', N'Máy giặt Toshiba Inverter 10.5 kg AW-DUM1150HV - giặt sạch sâu, bảo vệ sợi vải và tiết kiệm nước, điện.', N'Máy giặt Toshiba Inverter 10.5 kg AW-DUM1150HV chính hãng Toshiba, sản xuất tại Thái Lan. Sản phẩm giặt sạch sâu, bảo vệ sợi vải và tiết kiệm nước, điện. Bảo hành chính hãng 24 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Khối lượng giặt": "10.5 kg", "Loại máy": "Cửa trên", "Động cơ": "Inverter truyền động trực tiếp", "Tốc độ quay vắt": "800 vòng/phút", "Thương hiệu": "Toshiba", "Xuất xứ": "Thái Lan", "Bảo hành": "24 tháng"}', 5082, 0, 1, '2025-09-20T20:24:41', '2026-06-17T13:31:29'),
(12, 'EWF1024P5WB', N'Máy giặt Electrolux Inverter 10 kg EWF1024P5WB', 'may-giat-electrolux-inverter-10-kg-ewf1024p5wb', 2, 9, 10490000, 9290000, 40, 24, N'Thái Lan', N'Máy giặt Electrolux Inverter 10 kg EWF1024P5WB - giặt sạch sâu, bảo vệ sợi vải và tiết kiệm nước, điện.', N'Máy giặt Electrolux Inverter 10 kg EWF1024P5WB chính hãng Electrolux, sản xuất tại Thái Lan. Sản phẩm giặt sạch sâu, bảo vệ sợi vải và tiết kiệm nước, điện. Bảo hành chính hãng 24 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Khối lượng giặt": "10 kg", "Loại máy": "Cửa trước", "Động cơ": "Inverter", "Tốc độ quay vắt": "1200 vòng/phút", "Thương hiệu": "Electrolux", "Xuất xứ": "Thái Lan", "Bảo hành": "24 tháng"}', 4784, 0, 1, '2025-10-02T18:36:18', '2025-10-17T15:38:42'),
(13, 'EWW1142Q7WB', N'Máy giặt sấy Electrolux Inverter 11 kg/7 kg EWW1142Q7WB', 'may-giat-say-electrolux-inverter-11-kg-7-kg-eww1142q7wb', 2, 9, 18990000, 16490000, 17, 24, N'Thái Lan', N'Máy giặt sấy Electrolux Inverter 11 kg/7 kg EWW1142Q7WB - giặt sạch sâu, bảo vệ sợi vải và tiết kiệm nước, điện.', N'Máy giặt sấy Electrolux Inverter 11 kg/7 kg EWW1142Q7WB chính hãng Electrolux, sản xuất tại Thái Lan. Sản phẩm giặt sạch sâu, bảo vệ sợi vải và tiết kiệm nước, điện. Bảo hành chính hãng 24 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Khối lượng giặt": "11 kg", "Khối lượng sấy": "7 kg", "Loại máy": "Cửa trước", "Động cơ": "Inverter", "Thương hiệu": "Electrolux", "Xuất xứ": "Thái Lan", "Bảo hành": "24 tháng"}', 1058, 0, 1, '2025-09-29T19:21:58', '2026-10-18T16:06:10'),
(14, 'FTKB25ZVMV', N'Điều hòa Daikin Inverter 1 HP FTKB25ZVMV', 'dieu-hoa-daikin-inverter-1-hp-ftkb25zvmv', 3, 7, 10490000, 9690000, 24, 12, N'Việt Nam', N'Điều hòa Daikin Inverter 1 HP FTKB25ZVMV - làm lạnh nhanh, vận hành êm ái, tiết kiệm điện năng.', N'Điều hòa Daikin Inverter 1 HP FTKB25ZVMV chính hãng Daikin, sản xuất tại Việt Nam. Sản phẩm làm lạnh nhanh, vận hành êm ái, tiết kiệm điện năng. Bảo hành chính hãng 12 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Công suất": "1 HP - 9.000 BTU", "Phạm vi làm lạnh": "Dưới 15 m2", "Loại máy": "Một chiều Inverter", "Gas": "R32", "Thương hiệu": "Daikin", "Xuất xứ": "Việt Nam", "Bảo hành": "12 tháng"}', 3365, 0, 1, '2025-09-26T15:35:47', '2026-10-10T10:50:23'),
(15, 'FTKF35ZVMV', N'Điều hòa Daikin Inverter 1.5 HP FTKF35ZVMV', 'dieu-hoa-daikin-inverter-1-5-hp-ftkf35zvmv', 3, 7, 14990000, NULL, 2, 12, N'Việt Nam', N'Điều hòa Daikin Inverter 1.5 HP FTKF35ZVMV - làm lạnh nhanh, vận hành êm ái, tiết kiệm điện năng.', N'Điều hòa Daikin Inverter 1.5 HP FTKF35ZVMV chính hãng Daikin, sản xuất tại Việt Nam. Sản phẩm làm lạnh nhanh, vận hành êm ái, tiết kiệm điện năng. Bảo hành chính hãng 12 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Công suất": "1.5 HP - 12.000 BTU", "Phạm vi làm lạnh": "15 - 20 m2", "Loại máy": "Một chiều Inverter", "Gas": "R32", "Thương hiệu": "Daikin", "Xuất xứ": "Việt Nam", "Bảo hành": "12 tháng"}', 1545, 1, 1, '2025-10-03T16:41:54', '2026-09-08T04:41:42'),
(16, 'CU-CS-PU9ZKH-8M', N'Điều hòa Panasonic Inverter 1 HP CU/CS-PU9ZKH-8M', 'dieu-hoa-panasonic-inverter-1-hp-cu-cs-pu9zkh-8m', 3, 3, 10990000, 9990000, 12, 12, N'Malaysia', N'Điều hòa Panasonic Inverter 1 HP CU/CS-PU9ZKH-8M - làm lạnh nhanh, vận hành êm ái, tiết kiệm điện năng.', N'Điều hòa Panasonic Inverter 1 HP CU/CS-PU9ZKH-8M chính hãng Panasonic, sản xuất tại Malaysia. Sản phẩm làm lạnh nhanh, vận hành êm ái, tiết kiệm điện năng. Bảo hành chính hãng 12 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Công suất": "1 HP - 9.000 BTU", "Phạm vi làm lạnh": "Dưới 15 m2", "Loại máy": "Một chiều Inverter", "Lọc khí": "Nanoe-G", "Thương hiệu": "Panasonic", "Xuất xứ": "Malaysia", "Bảo hành": "12 tháng"}', 5880, 1, 1, '2025-09-27T22:15:37', '2026-05-01T15:06:22'),
(17, 'V13WIN1', N'Điều hòa LG Dual Inverter 1.5 HP V13WIN1', 'dieu-hoa-lg-dual-inverter-1-5-hp-v13win1', 3, 2, 11490000, 10290000, 28, 24, N'Thái Lan', N'Điều hòa LG Dual Inverter 1.5 HP V13WIN1 - làm lạnh nhanh, vận hành êm ái, tiết kiệm điện năng.', N'Điều hòa LG Dual Inverter 1.5 HP V13WIN1 chính hãng LG, sản xuất tại Thái Lan. Sản phẩm làm lạnh nhanh, vận hành êm ái, tiết kiệm điện năng. Bảo hành chính hãng 24 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Công suất": "1.5 HP - 12.000 BTU", "Phạm vi làm lạnh": "15 - 20 m2", "Loại máy": "Một chiều Dual Inverter", "Gas": "R32", "Thương hiệu": "LG", "Xuất xứ": "Thái Lan", "Bảo hành": "24 tháng"}', 3604, 0, 1, '2025-10-06T19:24:29', '2026-10-09T12:42:57'),
(18, 'AR10DYHZAWKNSV', N'Điều hòa Samsung WindFree Inverter 1 HP AR10DYHZAWKNSV', 'dieu-hoa-samsung-windfree-inverter-1-hp-ar10dyhzawknsv', 3, 1, 9490000, 8490000, 19, 24, N'Thái Lan', N'Điều hòa Samsung WindFree Inverter 1 HP AR10DYHZAWKNSV - làm lạnh nhanh, vận hành êm ái, tiết kiệm điện năng.', N'Điều hòa Samsung WindFree Inverter 1 HP AR10DYHZAWKNSV chính hãng Samsung, sản xuất tại Thái Lan. Sản phẩm làm lạnh nhanh, vận hành êm ái, tiết kiệm điện năng. Bảo hành chính hãng 24 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Công suất": "1 HP - 9.000 BTU", "Phạm vi làm lạnh": "Dưới 15 m2", "Loại máy": "Một chiều Inverter", "Công nghệ": "WindFree", "Thương hiệu": "Samsung", "Xuất xứ": "Thái Lan", "Bảo hành": "24 tháng"}', 5791, 0, 1, '2025-10-11T15:51:25', '2026-10-17T19:47:09'),
(19, 'RAS-H10C4KCVG-V', N'Điều hòa Toshiba Inverter 1 HP RAS-H10C4KCVG-V', 'dieu-hoa-toshiba-inverter-1-hp-ras-h10c4kcvg-v', 3, 5, 8990000, NULL, 45, 24, N'Thái Lan', N'Điều hòa Toshiba Inverter 1 HP RAS-H10C4KCVG-V - làm lạnh nhanh, vận hành êm ái, tiết kiệm điện năng.', N'Điều hòa Toshiba Inverter 1 HP RAS-H10C4KCVG-V chính hãng Toshiba, sản xuất tại Thái Lan. Sản phẩm làm lạnh nhanh, vận hành êm ái, tiết kiệm điện năng. Bảo hành chính hãng 24 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Công suất": "1 HP - 9.000 BTU", "Phạm vi làm lạnh": "Dưới 15 m2", "Loại máy": "Một chiều Inverter", "Gas": "R32", "Thương hiệu": "Toshiba", "Xuất xứ": "Thái Lan", "Bảo hành": "24 tháng"}', 4141, 0, 1, '2025-09-20T00:32:28', '2026-10-19T20:03:01'),
(20, 'GC-09IS35', N'Điều hòa Casper Inverter 1 HP GC-09IS35', 'dieu-hoa-casper-inverter-1-hp-gc-09is35', 3, 17, 6290000, 5690000, 16, 36, N'Thái Lan', N'Điều hòa Casper Inverter 1 HP GC-09IS35 - làm lạnh nhanh, vận hành êm ái, tiết kiệm điện năng.', N'Điều hòa Casper Inverter 1 HP GC-09IS35 chính hãng Casper, sản xuất tại Thái Lan. Sản phẩm làm lạnh nhanh, vận hành êm ái, tiết kiệm điện năng. Bảo hành chính hãng 36 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Công suất": "1 HP - 9.000 BTU", "Phạm vi làm lạnh": "Dưới 15 m2", "Loại máy": "Một chiều Inverter", "Gas": "R32", "Thương hiệu": "Casper", "Xuất xứ": "Thái Lan", "Bảo hành": "36 tháng"}', 1800, 0, 1, '2025-10-05T01:32:26', '2026-07-24T20:49:47');
INSERT INTO SanPham (MaSanPham, MaSKU, TenSanPham, DuongDan, MaLoai, MaThuongHieu, GiaBan, GiaKhuyenMai, SoLuongTon, BaoHanhThang, XuatXu, MoTaNgan, MoTaChiTiet, ThongSoKyThuat, LuotXem, NoiBat, TrangThai, NgayTao, NgayCapNhat) VALUES
(21, 'UA55DU7000', N'Smart Tivi Samsung Crystal UHD 4K 55 inch UA55DU7000', 'smart-tivi-samsung-crystal-uhd-4k-55-inch-ua55du7000', 4, 1, 12990000, 10990000, 29, 24, N'Việt Nam', N'Smart Tivi Samsung Crystal UHD 4K 55 inch UA55DU7000 - hình ảnh sắc nét, âm thanh sống động, kho ứng dụng giải trí phong phú.', N'Smart Tivi Samsung Crystal UHD 4K 55 inch UA55DU7000 chính hãng Samsung, sản xuất tại Việt Nam. Sản phẩm hình ảnh sắc nét, âm thanh sống động, kho ứng dụng giải trí phong phú. Bảo hành chính hãng 24 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Kích thước màn hình": "55 inch", "Độ phân giải": "4K (3840 x 2160)", "Hệ điều hành": "Tizen OS", "Tần số quét": "60 Hz", "Thương hiệu": "Samsung", "Xuất xứ": "Việt Nam", "Bảo hành": "24 tháng"}', 3803, 0, 1, '2025-10-05T04:11:49', '2026-10-18T21:56:18'),
(22, '50UT8050PSB', N'Smart Tivi LG 4K 50 inch 50UT8050PSB', 'smart-tivi-lg-4k-50-inch-50ut8050psb', 4, 2, 10490000, 8990000, 43, 24, N'Indonesia', N'Smart Tivi LG 4K 50 inch 50UT8050PSB - hình ảnh sắc nét, âm thanh sống động, kho ứng dụng giải trí phong phú.', N'Smart Tivi LG 4K 50 inch 50UT8050PSB chính hãng LG, sản xuất tại Indonesia. Sản phẩm hình ảnh sắc nét, âm thanh sống động, kho ứng dụng giải trí phong phú. Bảo hành chính hãng 24 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Kích thước màn hình": "50 inch", "Độ phân giải": "4K (3840 x 2160)", "Hệ điều hành": "webOS", "Tần số quét": "60 Hz", "Thương hiệu": "LG", "Xuất xứ": "Indonesia", "Bảo hành": "24 tháng"}', 340, 0, 1, '2025-09-24T10:36:57', '2026-06-22T13:59:59'),
(23, 'K-55S30', N'Google Tivi Sony 4K 55 inch K-55S30', 'google-tivi-sony-4k-55-inch-k-55s30', 4, 4, 16990000, 14990000, 45, 24, N'Malaysia', N'Google Tivi Sony 4K 55 inch K-55S30 - hình ảnh sắc nét, âm thanh sống động, kho ứng dụng giải trí phong phú.', N'Google Tivi Sony 4K 55 inch K-55S30 chính hãng Sony, sản xuất tại Malaysia. Sản phẩm hình ảnh sắc nét, âm thanh sống động, kho ứng dụng giải trí phong phú. Bảo hành chính hãng 24 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Kích thước màn hình": "55 inch", "Độ phân giải": "4K (3840 x 2160)", "Hệ điều hành": "Google TV", "Bộ xử lý": "X1 4K HDR", "Thương hiệu": "Sony", "Xuất xứ": "Malaysia", "Bảo hành": "24 tháng"}', 287, 0, 1, '2025-10-08T20:44:34', '2026-10-19T12:53:10'),
(24, 'K-65XR70', N'Google Tivi Sony Bravia 7 Mini LED 65 inch K-65XR70', 'google-tivi-sony-bravia-7-mini-led-65-inch-k-65xr70', 4, 4, 34990000, 31990000, 2, 24, N'Malaysia', N'Google Tivi Sony Bravia 7 Mini LED 65 inch K-65XR70 - hình ảnh sắc nét, âm thanh sống động, kho ứng dụng giải trí phong phú.', N'Google Tivi Sony Bravia 7 Mini LED 65 inch K-65XR70 chính hãng Sony, sản xuất tại Malaysia. Sản phẩm hình ảnh sắc nét, âm thanh sống động, kho ứng dụng giải trí phong phú. Bảo hành chính hãng 24 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Kích thước màn hình": "65 inch", "Độ phân giải": "4K (3840 x 2160)", "Công nghệ màn hình": "Mini LED", "Tần số quét": "120 Hz", "Thương hiệu": "Sony", "Xuất xứ": "Malaysia", "Bảo hành": "24 tháng"}', 2984, 1, 1, '2025-10-07T23:14:05', '2026-10-15T22:36:31'),
(25, 'L43MA-SSEA', N'Google Tivi Xiaomi A Pro 4K 43 inch L43MA-SSEA', 'google-tivi-xiaomi-a-pro-4k-43-inch-l43ma-ssea', 4, 11, 7490000, 6490000, 16, 24, N'Việt Nam', N'Google Tivi Xiaomi A Pro 4K 43 inch L43MA-SSEA - hình ảnh sắc nét, âm thanh sống động, kho ứng dụng giải trí phong phú.', N'Google Tivi Xiaomi A Pro 4K 43 inch L43MA-SSEA chính hãng Xiaomi, sản xuất tại Việt Nam. Sản phẩm hình ảnh sắc nét, âm thanh sống động, kho ứng dụng giải trí phong phú. Bảo hành chính hãng 24 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Kích thước màn hình": "43 inch", "Độ phân giải": "4K (3840 x 2160)", "Hệ điều hành": "Google TV", "Công nghệ màn hình": "QLED", "Thương hiệu": "Xiaomi", "Xuất xứ": "Việt Nam", "Bảo hành": "24 tháng"}', 2950, 0, 1, '2025-09-27T09:40:13', '2026-10-03T00:10:29'),
(26, '43FGS610', N'Smart Tivi Casper Full HD 43 inch 43FGS610', 'smart-tivi-casper-full-hd-43-inch-43fgs610', 4, 17, 5290000, NULL, 0, 24, N'Thái Lan', N'Smart Tivi Casper Full HD 43 inch 43FGS610 - hình ảnh sắc nét, âm thanh sống động, kho ứng dụng giải trí phong phú.', N'Smart Tivi Casper Full HD 43 inch 43FGS610 chính hãng Casper, sản xuất tại Thái Lan. Sản phẩm hình ảnh sắc nét, âm thanh sống động, kho ứng dụng giải trí phong phú. Bảo hành chính hãng 24 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Kích thước màn hình": "43 inch", "Độ phân giải": "Full HD (1920 x 1080)", "Hệ điều hành": "Android TV", "Tần số quét": "60 Hz", "Thương hiệu": "Casper", "Xuất xứ": "Thái Lan", "Bảo hành": "24 tháng"}', 3672, 1, 1, '2025-10-08T10:51:22', '2026-07-13T08:13:58'),
(27, 'OLED55C4PSA', N'Smart Tivi LG OLED evo 4K 55 inch OLED55C4PSA', 'smart-tivi-lg-oled-evo-4k-55-inch-oled55c4psa', 4, 2, 32990000, 27990000, 21, 24, N'Indonesia', N'Smart Tivi LG OLED evo 4K 55 inch OLED55C4PSA - hình ảnh sắc nét, âm thanh sống động, kho ứng dụng giải trí phong phú.', N'Smart Tivi LG OLED evo 4K 55 inch OLED55C4PSA chính hãng LG, sản xuất tại Indonesia. Sản phẩm hình ảnh sắc nét, âm thanh sống động, kho ứng dụng giải trí phong phú. Bảo hành chính hãng 24 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Kích thước màn hình": "55 inch", "Độ phân giải": "4K (3840 x 2160)", "Công nghệ màn hình": "OLED evo", "Tần số quét": "144 Hz", "Thương hiệu": "LG", "Xuất xứ": "Indonesia", "Bảo hành": "24 tháng"}', 2577, 1, 1, '2025-10-01T19:03:55', '2026-08-12T18:10:51'),
(28, 'SR-CL188WRAM', N'Nồi cơm điện tử Panasonic 1.8 lít SR-CL188WRAM', 'noi-com-dien-tu-panasonic-1-8-lit-sr-cl188wram', 5, 3, 2690000, 2390000, 27, 12, N'Việt Nam', N'Nồi cơm điện tử Panasonic 1.8 lít SR-CL188WRAM - nấu cơm chín đều, giữ ấm lâu, dễ vệ sinh.', N'Nồi cơm điện tử Panasonic 1.8 lít SR-CL188WRAM chính hãng Panasonic, sản xuất tại Việt Nam. Sản phẩm nấu cơm chín đều, giữ ấm lâu, dễ vệ sinh. Bảo hành chính hãng 12 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Dung tích": "1.8 lít", "Loại nồi": "Điện tử", "Công suất": "670 W", "Chất liệu lòng nồi": "Hợp kim nhôm phủ chống dính", "Thương hiệu": "Panasonic", "Xuất xứ": "Việt Nam", "Bảo hành": "12 tháng"}', 5209, 0, 1, '2025-09-28T07:43:33', '2026-10-19T15:55:22'),
(29, 'KS-COM18V', N'Nồi cơm điện Sharp 1.8 lít KS-COM18V', 'noi-com-dien-sharp-1-8-lit-ks-com18v', 5, 6, 1190000, NULL, 25, 12, N'Thái Lan', N'Nồi cơm điện Sharp 1.8 lít KS-COM18V - nấu cơm chín đều, giữ ấm lâu, dễ vệ sinh.', N'Nồi cơm điện Sharp 1.8 lít KS-COM18V chính hãng Sharp, sản xuất tại Thái Lan. Sản phẩm nấu cơm chín đều, giữ ấm lâu, dễ vệ sinh. Bảo hành chính hãng 12 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Dung tích": "1.8 lít", "Loại nồi": "Nắp gài", "Công suất": "650 W", "Chất liệu lòng nồi": "Hợp kim nhôm phủ chống dính", "Thương hiệu": "Sharp", "Xuất xứ": "Thái Lan", "Bảo hành": "12 tháng"}', 4452, 0, 1, '2025-09-20T16:31:04', '2026-10-19T16:03:33'),
(30, 'RC-18IX1PV', N'Nồi cơm cao tần Toshiba 1.8 lít RC-18IX1PV', 'noi-com-cao-tan-toshiba-1-8-lit-rc-18ix1pv', 5, 5, 4990000, 4290000, 28, 12, N'Thái Lan', N'Nồi cơm cao tần Toshiba 1.8 lít RC-18IX1PV - nấu cơm chín đều, giữ ấm lâu, dễ vệ sinh.', N'Nồi cơm cao tần Toshiba 1.8 lít RC-18IX1PV chính hãng Toshiba, sản xuất tại Thái Lan. Sản phẩm nấu cơm chín đều, giữ ấm lâu, dễ vệ sinh. Bảo hành chính hãng 12 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Dung tích": "1.8 lít", "Loại nồi": "Cao tần (IH)", "Công suất": "1200 W", "Chất liệu lòng nồi": "Niêu đúc phủ kim cương", "Thương hiệu": "Toshiba", "Xuất xứ": "Thái Lan", "Bảo hành": "12 tháng"}', 2833, 0, 1, '2025-09-23T11:23:32', '2026-08-29T05:36:34');
INSERT INTO SanPham (MaSanPham, MaSKU, TenSanPham, DuongDan, MaLoai, MaThuongHieu, GiaBan, GiaKhuyenMai, SoLuongTon, BaoHanhThang, XuatXu, MoTaNgan, MoTaChiTiet, ThongSoKyThuat, LuotXem, NoiBat, TrangThai, NgayTao, NgayCapNhat) VALUES
(31, 'SHD8661', N'Nồi cơm điện Sunhouse 1.8 lít SHD8661', 'noi-com-dien-sunhouse-1-8-lit-shd8661', 5, 12, 690000, 590000, 38, 12, N'Việt Nam', N'Nồi cơm điện Sunhouse 1.8 lít SHD8661 - nấu cơm chín đều, giữ ấm lâu, dễ vệ sinh.', N'Nồi cơm điện Sunhouse 1.8 lít SHD8661 chính hãng Sunhouse, sản xuất tại Việt Nam. Sản phẩm nấu cơm chín đều, giữ ấm lâu, dễ vệ sinh. Bảo hành chính hãng 12 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Dung tích": "1.8 lít", "Loại nồi": "Nắp gài", "Công suất": "700 W", "Chất liệu lòng nồi": "Hợp kim nhôm phủ chống dính", "Thương hiệu": "Sunhouse", "Xuất xứ": "Việt Nam", "Bảo hành": "12 tháng"}', 379, 0, 1, '2025-10-03T07:11:58', '2026-10-18T16:06:10'),
(32, 'KG18RC1', N'Nồi cơm điện tử Kangaroo 1.8 lít KG18RC1', 'noi-com-dien-tu-kangaroo-1-8-lit-kg18rc1', 5, 13, 1290000, NULL, 14, 12, N'Việt Nam', N'Nồi cơm điện tử Kangaroo 1.8 lít KG18RC1 - nấu cơm chín đều, giữ ấm lâu, dễ vệ sinh.', N'Nồi cơm điện tử Kangaroo 1.8 lít KG18RC1 chính hãng Kangaroo, sản xuất tại Việt Nam. Sản phẩm nấu cơm chín đều, giữ ấm lâu, dễ vệ sinh. Bảo hành chính hãng 12 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Dung tích": "1.8 lít", "Loại nồi": "Điện tử", "Công suất": "860 W", "Chất liệu lòng nồi": "Hợp kim nhôm phủ ceramic", "Thương hiệu": "Kangaroo", "Xuất xứ": "Việt Nam", "Bảo hành": "12 tháng"}', 658, 0, 1, '2025-10-01T15:18:35', '2026-09-07T15:59:41'),
(33, 'HD4515-66', N'Nồi cơm điện tử Philips 1.8 lít HD4515/66', 'noi-com-dien-tu-philips-1-8-lit-hd4515-66', 5, 10, 1890000, 1590000, 11, 24, N'Trung Quốc', N'Nồi cơm điện tử Philips 1.8 lít HD4515/66 - nấu cơm chín đều, giữ ấm lâu, dễ vệ sinh.', N'Nồi cơm điện tử Philips 1.8 lít HD4515/66 chính hãng Philips, sản xuất tại Trung Quốc. Sản phẩm nấu cơm chín đều, giữ ấm lâu, dễ vệ sinh. Bảo hành chính hãng 24 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Dung tích": "1.8 lít", "Loại nồi": "Điện tử", "Công suất": "860 W", "Chất liệu lòng nồi": "Hợp kim nhôm phủ chống dính", "Thương hiệu": "Philips", "Xuất xứ": "Trung Quốc", "Bảo hành": "24 tháng"}', 5542, 0, 1, '2025-10-03T23:20:42', '2026-09-28T22:24:52'),
(34, 'NA221-00', N'Nồi chiên không dầu Philips 6.2 lít NA221/00', 'noi-chien-khong-dau-philips-6-2-lit-na221-00', 6, 10, 2990000, 2490000, 24, 24, N'Trung Quốc', N'Nồi chiên không dầu Philips 6.2 lít NA221/00 - chiên nướng ít dầu mỡ, tốt cho sức khỏe, thao tác đơn giản.', N'Nồi chiên không dầu Philips 6.2 lít NA221/00 chính hãng Philips, sản xuất tại Trung Quốc. Sản phẩm chiên nướng ít dầu mỡ, tốt cho sức khỏe, thao tác đơn giản. Bảo hành chính hãng 24 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Dung tích": "6.2 lít", "Công suất": "1700 W", "Nhiệt độ": "40 - 200 độ C", "Điều khiển": "Cảm ứng", "Thương hiệu": "Philips", "Xuất xứ": "Trung Quốc", "Bảo hành": "24 tháng"}', 1071, 0, 1, '2025-09-23T15:16:32', '2026-09-24T09:06:32'),
(35, 'MAF10', N'Nồi chiên không dầu Xiaomi Smart Air Fryer 6.5 lít MAF10', 'noi-chien-khong-dau-xiaomi-smart-air-fryer-6-5-lit-maf10', 6, 11, 2190000, 1890000, 13, 12, N'Trung Quốc', N'Nồi chiên không dầu Xiaomi Smart Air Fryer 6.5 lít MAF10 - chiên nướng ít dầu mỡ, tốt cho sức khỏe, thao tác đơn giản.', N'Nồi chiên không dầu Xiaomi Smart Air Fryer 6.5 lít MAF10 chính hãng Xiaomi, sản xuất tại Trung Quốc. Sản phẩm chiên nướng ít dầu mỡ, tốt cho sức khỏe, thao tác đơn giản. Bảo hành chính hãng 12 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Dung tích": "6.5 lít", "Công suất": "1500 W", "Nhiệt độ": "40 - 200 độ C", "Kết nối": "Ứng dụng Mi Home", "Thương hiệu": "Xiaomi", "Xuất xứ": "Trung Quốc", "Bảo hành": "12 tháng"}', 302, 0, 1, '2025-09-22T00:36:29', '2026-02-12T10:54:10'),
(36, 'SHD4062', N'Nồi chiên không dầu Sunhouse 6 lít SHD4062', 'noi-chien-khong-dau-sunhouse-6-lit-shd4062', 6, 12, 1490000, 1190000, 42, 12, N'Trung Quốc', N'Nồi chiên không dầu Sunhouse 6 lít SHD4062 - chiên nướng ít dầu mỡ, tốt cho sức khỏe, thao tác đơn giản.', N'Nồi chiên không dầu Sunhouse 6 lít SHD4062 chính hãng Sunhouse, sản xuất tại Trung Quốc. Sản phẩm chiên nướng ít dầu mỡ, tốt cho sức khỏe, thao tác đơn giản. Bảo hành chính hãng 12 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Dung tích": "6 lít", "Công suất": "1500 W", "Nhiệt độ": "80 - 200 độ C", "Điều khiển": "Núm vặn", "Thương hiệu": "Sunhouse", "Xuất xứ": "Trung Quốc", "Bảo hành": "12 tháng"}', 5960, 1, 1, '2025-09-24T11:06:54', '2026-09-20T08:06:23'),
(37, 'KG7AF1', N'Nồi chiên không dầu Kangaroo 7 lít KG7AF1', 'noi-chien-khong-dau-kangaroo-7-lit-kg7af1', 6, 13, 1790000, NULL, 39, 12, N'Trung Quốc', N'Nồi chiên không dầu Kangaroo 7 lít KG7AF1 - chiên nướng ít dầu mỡ, tốt cho sức khỏe, thao tác đơn giản.', N'Nồi chiên không dầu Kangaroo 7 lít KG7AF1 chính hãng Kangaroo, sản xuất tại Trung Quốc. Sản phẩm chiên nướng ít dầu mỡ, tốt cho sức khỏe, thao tác đơn giản. Bảo hành chính hãng 12 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Dung tích": "7 lít", "Công suất": "1700 W", "Nhiệt độ": "80 - 200 độ C", "Điều khiển": "Cảm ứng", "Thương hiệu": "Kangaroo", "Xuất xứ": "Trung Quốc", "Bảo hành": "12 tháng"}', 4625, 0, 1, '2025-10-03T23:57:08', '2026-10-09T19:24:54'),
(38, 'EY501D15', N'Nồi chiên không dầu Tefal Easy Fry 4.2 lít EY501D15', 'noi-chien-khong-dau-tefal-easy-fry-4-2-lit-ey501d15', 6, 16, 2490000, 2190000, 11, 24, N'Trung Quốc', N'Nồi chiên không dầu Tefal Easy Fry 4.2 lít EY501D15 - chiên nướng ít dầu mỡ, tốt cho sức khỏe, thao tác đơn giản.', N'Nồi chiên không dầu Tefal Easy Fry 4.2 lít EY501D15 chính hãng Tefal, sản xuất tại Trung Quốc. Sản phẩm chiên nướng ít dầu mỡ, tốt cho sức khỏe, thao tác đơn giản. Bảo hành chính hãng 24 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Dung tích": "4.2 lít", "Công suất": "1500 W", "Nhiệt độ": "80 - 200 độ C", "Điều khiển": "Cảm ứng", "Thương hiệu": "Tefal", "Xuất xứ": "Trung Quốc", "Bảo hành": "24 tháng"}', 1224, 1, 1, '2025-09-21T10:20:57', '2026-10-04T18:34:30'),
(39, 'E6AF1-520K', N'Nồi chiên không dầu Electrolux 5 lít E6AF1-520K', 'noi-chien-khong-dau-electrolux-5-lit-e6af1-520k', 6, 9, 2290000, NULL, 18, 24, N'Trung Quốc', N'Nồi chiên không dầu Electrolux 5 lít E6AF1-520K - chiên nướng ít dầu mỡ, tốt cho sức khỏe, thao tác đơn giản.', N'Nồi chiên không dầu Electrolux 5 lít E6AF1-520K chính hãng Electrolux, sản xuất tại Trung Quốc. Sản phẩm chiên nướng ít dầu mỡ, tốt cho sức khỏe, thao tác đơn giản. Bảo hành chính hãng 24 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Dung tích": "5 lít", "Công suất": "1500 W", "Nhiệt độ": "80 - 200 độ C", "Điều khiển": "Cảm ứng", "Thương hiệu": "Electrolux", "Xuất xứ": "Trung Quốc", "Bảo hành": "24 tháng"}', 1973, 0, 1, '2025-09-20T06:06:55', '2026-10-20T12:56:33'),
(40, 'MG23K3575AS-SV', N'Lò vi sóng có nướng Samsung 23 lít MG23K3575AS/SV', 'lo-vi-song-co-nuong-samsung-23-lit-mg23k3575as-sv', 7, 1, 3290000, 2890000, 35, 12, N'Malaysia', N'Lò vi sóng có nướng Samsung 23 lít MG23K3575AS/SV - hâm nóng, rã đông nhanh chóng, tiện lợi cho gia đình bận rộn.', N'Lò vi sóng có nướng Samsung 23 lít MG23K3575AS/SV chính hãng Samsung, sản xuất tại Malaysia. Sản phẩm hâm nóng, rã đông nhanh chóng, tiện lợi cho gia đình bận rộn. Bảo hành chính hãng 12 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Dung tích": "23 lít", "Công suất vi sóng": "800 W", "Công suất nướng": "1100 W", "Điều khiển": "Điện tử", "Thương hiệu": "Samsung", "Xuất xứ": "Malaysia", "Bảo hành": "12 tháng"}', 2381, 0, 1, '2025-09-24T19:07:41', '2026-09-08T21:48:58');
INSERT INTO SanPham (MaSanPham, MaSKU, TenSanPham, DuongDan, MaLoai, MaThuongHieu, GiaBan, GiaKhuyenMai, SoLuongTon, BaoHanhThang, XuatXu, MoTaNgan, MoTaChiTiet, ThongSoKyThuat, LuotXem, NoiBat, TrangThai, NgayTao, NgayCapNhat) VALUES
(41, 'R-205VN-S', N'Lò vi sóng Sharp 20 lít R-205VN(S)', 'lo-vi-song-sharp-20-lit-r-205vn-s', 7, 6, 1690000, 1490000, 4, 12, N'Thái Lan', N'Lò vi sóng Sharp 20 lít R-205VN(S) - hâm nóng, rã đông nhanh chóng, tiện lợi cho gia đình bận rộn.', N'Lò vi sóng Sharp 20 lít R-205VN(S) chính hãng Sharp, sản xuất tại Thái Lan. Sản phẩm hâm nóng, rã đông nhanh chóng, tiện lợi cho gia đình bận rộn. Bảo hành chính hãng 12 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Dung tích": "20 lít", "Công suất vi sóng": "800 W", "Điều khiển": "Núm vặn cơ", "Thương hiệu": "Sharp", "Xuất xứ": "Thái Lan", "Bảo hành": "12 tháng"}', 5388, 0, 1, '2025-10-04T02:59:00', '2026-10-08T21:07:45'),
(42, 'NN-ST34NBYUE', N'Lò vi sóng Panasonic 25 lít NN-ST34NBYUE', 'lo-vi-song-panasonic-25-lit-nn-st34nbyue', 7, 3, 2990000, NULL, 14, 12, N'Trung Quốc', N'Lò vi sóng Panasonic 25 lít NN-ST34NBYUE - hâm nóng, rã đông nhanh chóng, tiện lợi cho gia đình bận rộn.', N'Lò vi sóng Panasonic 25 lít NN-ST34NBYUE chính hãng Panasonic, sản xuất tại Trung Quốc. Sản phẩm hâm nóng, rã đông nhanh chóng, tiện lợi cho gia đình bận rộn. Bảo hành chính hãng 12 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Dung tích": "25 lít", "Công suất vi sóng": "800 W", "Điều khiển": "Điện tử", "Thương hiệu": "Panasonic", "Xuất xứ": "Trung Quốc", "Bảo hành": "12 tháng"}', 3371, 0, 1, '2025-09-30T04:00:39', '2026-03-13T09:29:03'),
(43, 'EMM2318X', N'Lò vi sóng Electrolux 23 lít EMM2318X', 'lo-vi-song-electrolux-23-lit-emm2318x', 7, 9, 2190000, 1990000, 9, 24, N'Trung Quốc', N'Lò vi sóng Electrolux 23 lít EMM2318X - hâm nóng, rã đông nhanh chóng, tiện lợi cho gia đình bận rộn.', N'Lò vi sóng Electrolux 23 lít EMM2318X chính hãng Electrolux, sản xuất tại Trung Quốc. Sản phẩm hâm nóng, rã đông nhanh chóng, tiện lợi cho gia đình bận rộn. Bảo hành chính hãng 24 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Dung tích": "23 lít", "Công suất vi sóng": "800 W", "Công suất nướng": "1000 W", "Điều khiển": "Núm vặn cơ", "Thương hiệu": "Electrolux", "Xuất xứ": "Trung Quốc", "Bảo hành": "24 tháng"}', 4023, 0, 1, '2025-10-11T10:18:28', '2026-10-19T17:32:37'),
(44, 'MW2-MM20PF-WH', N'Lò vi sóng Toshiba 20 lít MW2-MM20PF(WH)', 'lo-vi-song-toshiba-20-lit-mw2-mm20pf-wh', 7, 5, 1590000, NULL, 36, 12, N'Trung Quốc', N'Lò vi sóng Toshiba 20 lít MW2-MM20PF(WH) - hâm nóng, rã đông nhanh chóng, tiện lợi cho gia đình bận rộn.', N'Lò vi sóng Toshiba 20 lít MW2-MM20PF(WH) chính hãng Toshiba, sản xuất tại Trung Quốc. Sản phẩm hâm nóng, rã đông nhanh chóng, tiện lợi cho gia đình bận rộn. Bảo hành chính hãng 12 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Dung tích": "20 lít", "Công suất vi sóng": "800 W", "Điều khiển": "Núm vặn cơ", "Thương hiệu": "Toshiba", "Xuất xứ": "Trung Quốc", "Bảo hành": "12 tháng"}', 5796, 0, 1, '2025-10-06T10:26:19', '2026-08-29T05:36:34'),
(45, 'SHD6800', N'Bếp từ đơn Sunhouse SHD6800', 'bep-tu-don-sunhouse-shd6800', 8, 12, 890000, 790000, 17, 12, N'Việt Nam', N'Bếp từ đơn Sunhouse SHD6800 - nấu nhanh, an toàn, mặt kính dễ lau chùi.', N'Bếp từ đơn Sunhouse SHD6800 chính hãng Sunhouse, sản xuất tại Việt Nam. Sản phẩm nấu nhanh, an toàn, mặt kính dễ lau chùi. Bảo hành chính hãng 12 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Số vùng nấu": "1", "Công suất": "2000 W", "Mặt bếp": "Kính chịu nhiệt", "Điều khiển": "Cảm ứng", "Thương hiệu": "Sunhouse", "Xuất xứ": "Việt Nam", "Bảo hành": "12 tháng"}', 1721, 1, 1, '2025-10-06T10:52:48', '2026-10-19T17:32:37'),
(46, 'KG499N', N'Bếp từ đôi Kangaroo KG499N', 'bep-tu-doi-kangaroo-kg499n', 8, 13, 5990000, 4990000, 33, 24, N'Malaysia', N'Bếp từ đôi Kangaroo KG499N - nấu nhanh, an toàn, mặt kính dễ lau chùi.', N'Bếp từ đôi Kangaroo KG499N chính hãng Kangaroo, sản xuất tại Malaysia. Sản phẩm nấu nhanh, an toàn, mặt kính dễ lau chùi. Bảo hành chính hãng 24 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Số vùng nấu": "2", "Công suất": "4000 W", "Mặt bếp": "Kính Ceramic", "Điều khiển": "Cảm ứng", "Thương hiệu": "Kangaroo", "Xuất xứ": "Malaysia", "Bảo hành": "24 tháng"}', 496, 0, 1, '2025-10-14T21:37:42', '2025-12-26T12:42:19'),
(47, 'HD4932-00', N'Bếp từ đơn Philips HD4932/00', 'bep-tu-don-philips-hd4932-00', 8, 10, 1390000, NULL, 42, 24, N'Trung Quốc', N'Bếp từ đơn Philips HD4932/00 - nấu nhanh, an toàn, mặt kính dễ lau chùi.', N'Bếp từ đơn Philips HD4932/00 chính hãng Philips, sản xuất tại Trung Quốc. Sản phẩm nấu nhanh, an toàn, mặt kính dễ lau chùi. Bảo hành chính hãng 24 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Số vùng nấu": "1", "Công suất": "2100 W", "Mặt bếp": "Kính chịu nhiệt", "Điều khiển": "Cảm ứng", "Thương hiệu": "Philips", "Xuất xứ": "Trung Quốc", "Bảo hành": "24 tháng"}', 2015, 1, 1, '2025-10-09T18:19:58', '2026-08-31T12:16:09'),
(48, 'EHI7280BB', N'Bếp từ đôi âm Electrolux EHI7280BB', 'bep-tu-doi-am-electrolux-ehi7280bb', 8, 9, 13990000, 11990000, 45, 24, N'Đức', N'Bếp từ đôi âm Electrolux EHI7280BB - nấu nhanh, an toàn, mặt kính dễ lau chùi.', N'Bếp từ đôi âm Electrolux EHI7280BB chính hãng Electrolux, sản xuất tại Đức. Sản phẩm nấu nhanh, an toàn, mặt kính dễ lau chùi. Bảo hành chính hãng 24 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Số vùng nấu": "2", "Công suất": "3600 W", "Mặt bếp": "Kính Schott Ceran", "Điều khiển": "Cảm ứng trượt", "Thương hiệu": "Electrolux", "Xuất xứ": "Đức", "Bảo hành": "24 tháng"}', 3511, 0, 1, '2025-10-13T06:57:03', '2026-10-14T08:05:22'),
(49, 'MCL01M', N'Bếp từ đơn Xiaomi Mijia Induction Cooker MCL01M', 'bep-tu-don-xiaomi-mijia-induction-cooker-mcl01m', 8, 11, 1190000, 990000, 44, 12, N'Trung Quốc', N'Bếp từ đơn Xiaomi Mijia Induction Cooker MCL01M - nấu nhanh, an toàn, mặt kính dễ lau chùi.', N'Bếp từ đơn Xiaomi Mijia Induction Cooker MCL01M chính hãng Xiaomi, sản xuất tại Trung Quốc. Sản phẩm nấu nhanh, an toàn, mặt kính dễ lau chùi. Bảo hành chính hãng 12 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Số vùng nấu": "1", "Công suất": "2100 W", "Mặt bếp": "Kính chịu nhiệt", "Kết nối": "Ứng dụng Mi Home", "Thương hiệu": "Xiaomi", "Xuất xứ": "Trung Quốc", "Bảo hành": "12 tháng"}', 1864, 0, 1, '2025-10-11T17:34:33', '2026-10-20T11:57:49'),
(50, 'KAROFI-L-I-50', N'Máy lọc nước RO Karofi KAQ-U95 10 lõi', 'may-loc-nuoc-ro-karofi-kaq-u95-10-loi', 9, 14, 7990000, 6990000, 27, 36, N'Việt Nam', N'Máy lọc nước RO Karofi KAQ-U95 10 lõi - lọc sạch tạp chất, vi khuẩn, cho nước uống trực tiếp an toàn.', N'Máy lọc nước RO Karofi KAQ-U95 10 lõi chính hãng Karofi, sản xuất tại Việt Nam. Sản phẩm lọc sạch tạp chất, vi khuẩn, cho nước uống trực tiếp an toàn. Bảo hành chính hãng 36 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Công nghệ lọc": "RO", "Số lõi lọc": "10", "Công suất lọc": "10 - 15 lít/giờ", "Kiểu dáng": "Tủ đứng", "Thương hiệu": "Karofi", "Xuất xứ": "Việt Nam", "Bảo hành": "36 tháng"}', 2920, 0, 1, '2025-10-06T23:13:47', '2026-10-08T21:07:45');
INSERT INTO SanPham (MaSanPham, MaSKU, TenSanPham, DuongDan, MaLoai, MaThuongHieu, GiaBan, GiaKhuyenMai, SoLuongTon, BaoHanhThang, XuatXu, MoTaNgan, MoTaChiTiet, ThongSoKyThuat, LuotXem, NoiBat, TrangThai, NgayTao, NgayCapNhat) VALUES
(51, 'KAD-D66', N'Máy lọc nước RO nóng lạnh Karofi KAD-D66', 'may-loc-nuoc-ro-nong-lanh-karofi-kad-d66', 9, 14, 9990000, 8490000, 25, 24, N'Việt Nam', N'Máy lọc nước RO nóng lạnh Karofi KAD-D66 - lọc sạch tạp chất, vi khuẩn, cho nước uống trực tiếp an toàn.', N'Máy lọc nước RO nóng lạnh Karofi KAD-D66 chính hãng Karofi, sản xuất tại Việt Nam. Sản phẩm lọc sạch tạp chất, vi khuẩn, cho nước uống trực tiếp an toàn. Bảo hành chính hãng 24 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Công nghệ lọc": "RO", "Số lõi lọc": "11", "Chức năng": "Nóng - Lạnh - Nguội", "Kiểu dáng": "Tủ đứng", "Thương hiệu": "Karofi", "Xuất xứ": "Việt Nam", "Bảo hành": "24 tháng"}', 3587, 0, 1, '2025-09-22T01:20:19', '2026-10-16T09:36:21'),
(52, 'KANGAROO-L-I-52', N'Máy lọc nước Hydrogen Kangaroo KG100HQ 10 lõi', 'may-loc-nuoc-hydrogen-kangaroo-kg100hq-10-loi', 9, 13, 8590000, 7290000, 43, 24, N'Việt Nam', N'Máy lọc nước Hydrogen Kangaroo KG100HQ 10 lõi - lọc sạch tạp chất, vi khuẩn, cho nước uống trực tiếp an toàn.', N'Máy lọc nước Hydrogen Kangaroo KG100HQ 10 lõi chính hãng Kangaroo, sản xuất tại Việt Nam. Sản phẩm lọc sạch tạp chất, vi khuẩn, cho nước uống trực tiếp an toàn. Bảo hành chính hãng 24 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Công nghệ lọc": "RO + Hydrogen", "Số lõi lọc": "10", "Công suất lọc": "10 - 12 lít/giờ", "Kiểu dáng": "Tủ đứng", "Thương hiệu": "Kangaroo", "Xuất xứ": "Việt Nam", "Bảo hành": "24 tháng"}', 5228, 0, 1, '2025-10-12T02:09:17', '2026-07-21T10:54:24'),
(53, 'SUNHOUSE-L-I-53', N'Máy lọc nước RO Sunhouse SHA88118K 10 lõi', 'may-loc-nuoc-ro-sunhouse-sha88118k-10-loi', 9, 12, 4990000, NULL, 20, 24, N'Việt Nam', N'Máy lọc nước RO Sunhouse SHA88118K 10 lõi - lọc sạch tạp chất, vi khuẩn, cho nước uống trực tiếp an toàn.', N'Máy lọc nước RO Sunhouse SHA88118K 10 lõi chính hãng Sunhouse, sản xuất tại Việt Nam. Sản phẩm lọc sạch tạp chất, vi khuẩn, cho nước uống trực tiếp an toàn. Bảo hành chính hãng 24 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Công nghệ lọc": "RO", "Số lõi lọc": "10", "Công suất lọc": "10 lít/giờ", "Kiểu dáng": "Tủ đứng", "Thương hiệu": "Sunhouse", "Xuất xứ": "Việt Nam", "Bảo hành": "24 tháng"}', 3227, 0, 1, '2025-09-23T23:14:33', '2026-09-20T08:06:23'),
(54, 'H1000G', N'Máy lọc nước Xiaomi Water Purifier H1000G', 'may-loc-nuoc-xiaomi-water-purifier-h1000g', 9, 11, 9490000, NULL, 0, 12, N'Trung Quốc', N'Máy lọc nước Xiaomi Water Purifier H1000G - lọc sạch tạp chất, vi khuẩn, cho nước uống trực tiếp an toàn.', N'Máy lọc nước Xiaomi Water Purifier H1000G chính hãng Xiaomi, sản xuất tại Trung Quốc. Sản phẩm lọc sạch tạp chất, vi khuẩn, cho nước uống trực tiếp an toàn. Bảo hành chính hãng 12 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Công nghệ lọc": "RO", "Số lõi lọc": "4 lõi tích hợp", "Công suất lọc": "1000G", "Kiểu dáng": "Để gầm", "Thương hiệu": "Xiaomi", "Xuất xứ": "Trung Quốc", "Bảo hành": "12 tháng"}', 1843, 0, 1, '2025-10-14T19:02:12', '2026-08-25T10:33:23'),
(55, 'FP-J30E-B', N'Máy lọc không khí Sharp FP-J30E-B', 'may-loc-khong-khi-sharp-fp-j30e-b', 10, 6, 3290000, 2890000, 29, 12, N'Thái Lan', N'Máy lọc không khí Sharp FP-J30E-B - lọc bụi mịn PM2.5, khử mùi, bảo vệ hệ hô hấp.', N'Máy lọc không khí Sharp FP-J30E-B chính hãng Sharp, sản xuất tại Thái Lan. Sản phẩm lọc bụi mịn PM2.5, khử mùi, bảo vệ hệ hô hấp. Bảo hành chính hãng 12 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Phạm vi lọc": "23 m2", "Bộ lọc": "HEPA, than hoạt tính", "Công nghệ": "Plasmacluster Ion", "Thương hiệu": "Sharp", "Xuất xứ": "Thái Lan", "Bảo hành": "12 tháng"}', 4517, 0, 1, '2025-09-20T07:40:48', '2026-10-08T21:07:45'),
(56, 'LITE', N'Máy lọc không khí Xiaomi Smart Air Purifier 4 Lite', 'may-loc-khong-khi-xiaomi-smart-air-purifier-4-lite', 10, 11, 3490000, 2790000, 18, 12, N'Trung Quốc', N'Máy lọc không khí Xiaomi Smart Air Purifier 4 Lite - lọc bụi mịn PM2.5, khử mùi, bảo vệ hệ hô hấp.', N'Máy lọc không khí Xiaomi Smart Air Purifier 4 Lite chính hãng Xiaomi, sản xuất tại Trung Quốc. Sản phẩm lọc bụi mịn PM2.5, khử mùi, bảo vệ hệ hô hấp. Bảo hành chính hãng 12 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Phạm vi lọc": "25 - 43 m2", "Bộ lọc": "HEPA H13", "Kết nối": "Ứng dụng Mi Home", "Thương hiệu": "Xiaomi", "Xuất xứ": "Trung Quốc", "Bảo hành": "12 tháng"}', 5997, 1, 1, '2025-10-13T00:29:33', '2026-08-01T21:30:52'),
(57, 'AC0820-20', N'Máy lọc không khí Philips AC0820/20', 'may-loc-khong-khi-philips-ac0820-20', 10, 10, 3990000, NULL, 43, 24, N'Trung Quốc', N'Máy lọc không khí Philips AC0820/20 - lọc bụi mịn PM2.5, khử mùi, bảo vệ hệ hô hấp.', N'Máy lọc không khí Philips AC0820/20 chính hãng Philips, sản xuất tại Trung Quốc. Sản phẩm lọc bụi mịn PM2.5, khử mùi, bảo vệ hệ hô hấp. Bảo hành chính hãng 24 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Phạm vi lọc": "49 m2", "Bộ lọc": "HEPA NanoProtect", "Cảm biến": "Chất lượng không khí", "Thương hiệu": "Philips", "Xuất xứ": "Trung Quốc", "Bảo hành": "24 tháng"}', 3834, 1, 1, '2025-09-25T21:32:30', '2026-10-18T11:50:49'),
(58, 'AX40R3030WM-SV', N'Máy lọc không khí Samsung AX40R3030WM/SV', 'may-loc-khong-khi-samsung-ax40r3030wm-sv', 10, 1, 4990000, 4290000, 18, 12, N'Hàn Quốc', N'Máy lọc không khí Samsung AX40R3030WM/SV - lọc bụi mịn PM2.5, khử mùi, bảo vệ hệ hô hấp.', N'Máy lọc không khí Samsung AX40R3030WM/SV chính hãng Samsung, sản xuất tại Hàn Quốc. Sản phẩm lọc bụi mịn PM2.5, khử mùi, bảo vệ hệ hô hấp. Bảo hành chính hãng 12 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Phạm vi lọc": "40 m2", "Bộ lọc": "HEPA, than hoạt tính", "Cảm biến": "Bụi mịn PM2.5", "Thương hiệu": "Samsung", "Xuất xứ": "Hàn Quốc", "Bảo hành": "12 tháng"}', 5093, 1, 1, '2025-09-28T08:51:50', '2026-09-25T21:31:52'),
(59, 'MC40UVM6', N'Máy lọc không khí Daikin MC40UVM6', 'may-loc-khong-khi-daikin-mc40uvm6', 10, 7, 6990000, NULL, 1, 12, N'Trung Quốc', N'Máy lọc không khí Daikin MC40UVM6 - lọc bụi mịn PM2.5, khử mùi, bảo vệ hệ hô hấp.', N'Máy lọc không khí Daikin MC40UVM6 chính hãng Daikin, sản xuất tại Trung Quốc. Sản phẩm lọc bụi mịn PM2.5, khử mùi, bảo vệ hệ hô hấp. Bảo hành chính hãng 12 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Phạm vi lọc": "31 m2", "Bộ lọc": "HEPA tĩnh điện", "Công nghệ": "Streamer", "Thương hiệu": "Daikin", "Xuất xứ": "Trung Quốc", "Bảo hành": "12 tháng"}', 2931, 0, 1, '2025-10-13T03:46:50', '2026-10-17T19:47:09'),
(60, 'F-409KB', N'Quạt đứng Panasonic F-409KB', 'quat-dung-panasonic-f-409kb', 11, 3, 2390000, NULL, 9, 12, N'Malaysia', N'Quạt đứng Panasonic F-409KB - làm mát dễ chịu, vận hành êm, tiết kiệm điện.', N'Quạt đứng Panasonic F-409KB chính hãng Panasonic, sản xuất tại Malaysia. Sản phẩm làm mát dễ chịu, vận hành êm, tiết kiệm điện. Bảo hành chính hãng 12 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Công suất": "52 W", "Số cánh": "5", "Số tốc độ gió": "3", "Điều khiển": "Remote", "Thương hiệu": "Panasonic", "Xuất xứ": "Malaysia", "Bảo hành": "12 tháng"}', 498, 0, 1, '2025-09-28T19:18:10', '2026-10-04T08:30:06');
INSERT INTO SanPham (MaSanPham, MaSKU, TenSanPham, DuongDan, MaLoai, MaThuongHieu, GiaBan, GiaKhuyenMai, SoLuongTon, BaoHanhThang, XuatXu, MoTaNgan, MoTaChiTiet, ThongSoKyThuat, LuotXem, NoiBat, TrangThai, NgayTao, NgayCapNhat) VALUES
(61, 'XIAOMI-2-61', N'Quạt đứng thông minh Xiaomi Smart Fan 2', 'quat-dung-thong-minh-xiaomi-smart-fan-2', 11, 11, 1690000, 1390000, 8, 12, N'Trung Quốc', N'Quạt đứng thông minh Xiaomi Smart Fan 2 - làm mát dễ chịu, vận hành êm, tiết kiệm điện.', N'Quạt đứng thông minh Xiaomi Smart Fan 2 chính hãng Xiaomi, sản xuất tại Trung Quốc. Sản phẩm làm mát dễ chịu, vận hành êm, tiết kiệm điện. Bảo hành chính hãng 12 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Công suất": "15 W", "Động cơ": "DC", "Số tốc độ gió": "100 cấp", "Kết nối": "Ứng dụng Mi Home", "Thương hiệu": "Xiaomi", "Xuất xứ": "Trung Quốc", "Bảo hành": "12 tháng"}', 5110, 0, 1, '2025-10-13T02:04:30', '2026-06-08T19:46:44'),
(62, 'SHD7721', N'Quạt điều hòa Sunhouse SHD7721', 'quat-dieu-hoa-sunhouse-shd7721', 11, 12, 3290000, 2690000, 18, 12, N'Trung Quốc', N'Quạt điều hòa Sunhouse SHD7721 - làm mát dễ chịu, vận hành êm, tiết kiệm điện.', N'Quạt điều hòa Sunhouse SHD7721 chính hãng Sunhouse, sản xuất tại Trung Quốc. Sản phẩm làm mát dễ chịu, vận hành êm, tiết kiệm điện. Bảo hành chính hãng 12 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Công suất": "110 W", "Dung tích bình nước": "35 lít", "Phạm vi làm mát": "30 m2", "Điều khiển": "Remote", "Thương hiệu": "Sunhouse", "Xuất xứ": "Trung Quốc", "Bảo hành": "12 tháng"}', 1006, 1, 1, '2025-10-02T21:38:36', '2026-10-19T16:12:39'),
(63, 'KG50F79', N'Quạt điều hòa Kangaroo KG50F79', 'quat-dieu-hoa-kangaroo-kg50f79', 11, 13, 3990000, 3490000, 0, 12, N'Trung Quốc', N'Quạt điều hòa Kangaroo KG50F79 - làm mát dễ chịu, vận hành êm, tiết kiệm điện.', N'Quạt điều hòa Kangaroo KG50F79 chính hãng Kangaroo, sản xuất tại Trung Quốc. Sản phẩm làm mát dễ chịu, vận hành êm, tiết kiệm điện. Bảo hành chính hãng 12 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Công suất": "130 W", "Dung tích bình nước": "40 lít", "Phạm vi làm mát": "35 m2", "Điều khiển": "Remote", "Thương hiệu": "Kangaroo", "Xuất xứ": "Trung Quốc", "Bảo hành": "12 tháng"}', 1189, 0, 0, '2025-09-29T00:14:52', '2026-05-09T09:07:21'),
(64, 'F-LSA10-H-VN', N'Quạt đứng Toshiba F-LSA10(H)VN', 'quat-dung-toshiba-f-lsa10-h-vn', 11, 5, 1490000, NULL, 20, 12, N'Trung Quốc', N'Quạt đứng Toshiba F-LSA10(H)VN - làm mát dễ chịu, vận hành êm, tiết kiệm điện.', N'Quạt đứng Toshiba F-LSA10(H)VN chính hãng Toshiba, sản xuất tại Trung Quốc. Sản phẩm làm mát dễ chịu, vận hành êm, tiết kiệm điện. Bảo hành chính hãng 12 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Công suất": "60 W", "Số cánh": "7", "Số tốc độ gió": "3", "Điều khiển": "Remote", "Thương hiệu": "Toshiba", "Xuất xứ": "Trung Quốc", "Bảo hành": "12 tháng"}', 5901, 0, 1, '2025-10-11T04:57:22', '2026-10-15T22:36:31'),
(65, 'PJ-W40RV', N'Quạt treo tường Sharp PJ-W40RV', 'quat-treo-tuong-sharp-pj-w40rv', 11, 6, 990000, NULL, 26, 12, N'Thái Lan', N'Quạt treo tường Sharp PJ-W40RV - làm mát dễ chịu, vận hành êm, tiết kiệm điện.', N'Quạt treo tường Sharp PJ-W40RV chính hãng Sharp, sản xuất tại Thái Lan. Sản phẩm làm mát dễ chịu, vận hành êm, tiết kiệm điện. Bảo hành chính hãng 12 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Công suất": "50 W", "Số cánh": "3", "Số tốc độ gió": "3", "Điều khiển": "Remote", "Thương hiệu": "Sharp", "Xuất xứ": "Thái Lan", "Bảo hành": "12 tháng"}', 1345, 0, 1, '2025-10-08T03:22:01', '2026-10-08T21:07:45'),
(66, 'XIAOMI-S20-66', N'Robot hút bụi lau nhà Xiaomi Robot Vacuum S20', 'robot-hut-bui-lau-nha-xiaomi-robot-vacuum-s20', 12, 11, 5990000, 4990000, 41, 12, N'Trung Quốc', N'Robot hút bụi lau nhà Xiaomi Robot Vacuum S20 - hút sạch bụi bẩn, gọn nhẹ, dễ sử dụng.', N'Robot hút bụi lau nhà Xiaomi Robot Vacuum S20 chính hãng Xiaomi, sản xuất tại Trung Quốc. Sản phẩm hút sạch bụi bẩn, gọn nhẹ, dễ sử dụng. Bảo hành chính hãng 12 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Lực hút": "5000 Pa", "Dung lượng pin": "3200 mAh", "Điều hướng": "LDS Laser", "Kết nối": "Ứng dụng Mi Home", "Thương hiệu": "Xiaomi", "Xuất xứ": "Trung Quốc", "Bảo hành": "12 tháng"}', 234, 0, 1, '2025-09-20T05:12:19', '2026-10-20T12:56:33'),
(67, 'VS20A95823W', N'Máy hút bụi không dây Samsung Bespoke Jet VS20A95823W', 'may-hut-bui-khong-day-samsung-bespoke-jet-vs20a95823w', 12, 1, 14990000, 12490000, 25, 24, N'Hàn Quốc', N'Máy hút bụi không dây Samsung Bespoke Jet VS20A95823W - hút sạch bụi bẩn, gọn nhẹ, dễ sử dụng.', N'Máy hút bụi không dây Samsung Bespoke Jet VS20A95823W chính hãng Samsung, sản xuất tại Hàn Quốc. Sản phẩm hút sạch bụi bẩn, gọn nhẹ, dễ sử dụng. Bảo hành chính hãng 24 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Công suất hút": "210 W", "Thời gian sử dụng": "60 phút", "Trạm sạc": "Tự động đổ bụi", "Thương hiệu": "Samsung", "Xuất xứ": "Hàn Quốc", "Bảo hành": "24 tháng"}', 3625, 0, 1, '2025-10-05T21:18:51', '2026-10-18T11:30:29'),
(68, 'XC3133-01', N'Máy hút bụi cầm tay Philips XC3133/01', 'may-hut-bui-cam-tay-philips-xc3133-01', 12, 10, 4490000, 3790000, 9, 24, N'Trung Quốc', N'Máy hút bụi cầm tay Philips XC3133/01 - hút sạch bụi bẩn, gọn nhẹ, dễ sử dụng.', N'Máy hút bụi cầm tay Philips XC3133/01 chính hãng Philips, sản xuất tại Trung Quốc. Sản phẩm hút sạch bụi bẩn, gọn nhẹ, dễ sử dụng. Bảo hành chính hãng 24 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Công suất hút": "150 W", "Thời gian sử dụng": "40 phút", "Loại máy": "Không dây", "Thương hiệu": "Philips", "Xuất xứ": "Trung Quốc", "Bảo hành": "24 tháng"}', 217, 0, 1, '2025-10-01T21:55:47', '2026-10-03T15:11:48'),
(69, 'Z1231', N'Máy hút bụi Electrolux Z1231', 'may-hut-bui-electrolux-z1231', 12, 9, 2590000, NULL, 22, 24, N'Trung Quốc', N'Máy hút bụi Electrolux Z1231 - hút sạch bụi bẩn, gọn nhẹ, dễ sử dụng.', N'Máy hút bụi Electrolux Z1231 chính hãng Electrolux, sản xuất tại Trung Quốc. Sản phẩm hút sạch bụi bẩn, gọn nhẹ, dễ sử dụng. Bảo hành chính hãng 24 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Công suất": "1600 W", "Dung tích hộp bụi": "1.2 lít", "Loại máy": "Có dây", "Thương hiệu": "Electrolux", "Xuất xứ": "Trung Quốc", "Bảo hành": "24 tháng"}', 1142, 0, 1, '2025-10-12T03:12:55', '2026-09-07T19:09:18'),
(70, 'CV-BM16', N'Máy hút bụi Hitachi CV-BM16', 'may-hut-bui-hitachi-cv-bm16', 12, 8, 3190000, 2790000, 2, 12, N'Thái Lan', N'Máy hút bụi Hitachi CV-BM16 - hút sạch bụi bẩn, gọn nhẹ, dễ sử dụng.', N'Máy hút bụi Hitachi CV-BM16 chính hãng Hitachi, sản xuất tại Thái Lan. Sản phẩm hút sạch bụi bẩn, gọn nhẹ, dễ sử dụng. Bảo hành chính hãng 12 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Công suất": "1600 W", "Dung tích túi bụi": "2 lít", "Loại máy": "Có dây", "Thương hiệu": "Hitachi", "Xuất xứ": "Thái Lan", "Bảo hành": "12 tháng"}', 1212, 0, 1, '2025-10-07T15:46:39', '2026-10-04T18:34:30');
INSERT INTO SanPham (MaSanPham, MaSKU, TenSanPham, DuongDan, MaLoai, MaThuongHieu, GiaBan, GiaKhuyenMai, SoLuongTon, BaoHanhThang, XuatXu, MoTaNgan, MoTaChiTiet, ThongSoKyThuat, LuotXem, NoiBat, TrangThai, NgayTao, NgayCapNhat) VALUES
(71, 'MC-CL573AN49', N'Máy hút bụi Panasonic MC-CL573AN49', 'may-hut-bui-panasonic-mc-cl573an49', 12, 3, 3590000, NULL, 37, 12, N'Malaysia', N'Máy hút bụi Panasonic MC-CL573AN49 - hút sạch bụi bẩn, gọn nhẹ, dễ sử dụng.', N'Máy hút bụi Panasonic MC-CL573AN49 chính hãng Panasonic, sản xuất tại Malaysia. Sản phẩm hút sạch bụi bẩn, gọn nhẹ, dễ sử dụng. Bảo hành chính hãng 12 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Công suất": "1800 W", "Dung tích hộp bụi": "2 lít", "Loại máy": "Có dây", "Thương hiệu": "Panasonic", "Xuất xứ": "Malaysia", "Bảo hành": "12 tháng"}', 2602, 1, 1, '2025-10-06T22:08:44', '2026-10-16T22:25:19'),
(72, 'ARISTON-FE-72', N'Bình nóng lạnh Ariston 20 lít SL2 20 RS 2.5 FE', 'binh-nong-lanh-ariston-20-lit-sl2-20-rs-2-5-fe', 13, 15, 3190000, 2790000, 30, 84, N'Việt Nam', N'Bình nóng lạnh Ariston 20 lít SL2 20 RS 2.5 FE - làm nóng nhanh, an toàn chống giật, giữ nhiệt lâu.', N'Bình nóng lạnh Ariston 20 lít SL2 20 RS 2.5 FE chính hãng Ariston, sản xuất tại Việt Nam. Sản phẩm làm nóng nhanh, an toàn chống giật, giữ nhiệt lâu. Bảo hành chính hãng 84 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Dung tích": "20 lít", "Công suất": "2500 W", "Kiểu bình": "Vuông, gián tiếp", "Chống giật": "ELCB", "Thương hiệu": "Ariston", "Xuất xứ": "Việt Nam", "Bảo hành": "84 tháng"}', 1243, 0, 1, '2025-10-01T17:30:55', '2026-10-13T20:20:27'),
(73, 'ARISTON-FE-73', N'Bình nóng lạnh Ariston 30 lít AN2 30 LUX 2.5 FE', 'binh-nong-lanh-ariston-30-lit-an2-30-lux-2-5-fe', 13, 15, 4490000, NULL, 15, 84, N'Việt Nam', N'Bình nóng lạnh Ariston 30 lít AN2 30 LUX 2.5 FE - làm nóng nhanh, an toàn chống giật, giữ nhiệt lâu.', N'Bình nóng lạnh Ariston 30 lít AN2 30 LUX 2.5 FE chính hãng Ariston, sản xuất tại Việt Nam. Sản phẩm làm nóng nhanh, an toàn chống giật, giữ nhiệt lâu. Bảo hành chính hãng 84 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Dung tích": "30 lít", "Công suất": "2500 W", "Kiểu bình": "Ngang, gián tiếp", "Chống giật": "ELCB", "Thương hiệu": "Ariston", "Xuất xứ": "Việt Nam", "Bảo hành": "84 tháng"}', 546, 0, 1, '2025-10-04T23:56:45', '2026-09-27T21:45:21'),
(74, 'DH-15HBMVW', N'Bình nóng lạnh Panasonic 15 lít DH-15HBMVW', 'binh-nong-lanh-panasonic-15-lit-dh-15hbmvw', 13, 3, 3390000, NULL, 44, 60, N'Việt Nam', N'Bình nóng lạnh Panasonic 15 lít DH-15HBMVW - làm nóng nhanh, an toàn chống giật, giữ nhiệt lâu.', N'Bình nóng lạnh Panasonic 15 lít DH-15HBMVW chính hãng Panasonic, sản xuất tại Việt Nam. Sản phẩm làm nóng nhanh, an toàn chống giật, giữ nhiệt lâu. Bảo hành chính hãng 60 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Dung tích": "15 lít", "Công suất": "2500 W", "Kiểu bình": "Vuông, gián tiếp", "Chống giật": "ELCB", "Thương hiệu": "Panasonic", "Xuất xứ": "Việt Nam", "Bảo hành": "60 tháng"}', 5484, 0, 1, '2025-09-27T04:55:30', '2026-10-08T13:17:58'),
(75, 'KG69A3', N'Bình nóng lạnh Kangaroo 30 lít KG69A3', 'binh-nong-lanh-kangaroo-30-lit-kg69a3', 13, 13, 2790000, 2390000, 13, 84, N'Việt Nam', N'Bình nóng lạnh Kangaroo 30 lít KG69A3 - làm nóng nhanh, an toàn chống giật, giữ nhiệt lâu.', N'Bình nóng lạnh Kangaroo 30 lít KG69A3 chính hãng Kangaroo, sản xuất tại Việt Nam. Sản phẩm làm nóng nhanh, an toàn chống giật, giữ nhiệt lâu. Bảo hành chính hãng 84 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Dung tích": "30 lít", "Công suất": "2500 W", "Kiểu bình": "Ngang, gián tiếp", "Chống giật": "ELCB", "Thương hiệu": "Kangaroo", "Xuất xứ": "Việt Nam", "Bảo hành": "84 tháng"}', 312, 0, 1, '2025-10-02T01:47:54', '2026-10-16T09:36:21'),
(76, 'HR2223-00', N'Máy xay sinh tố Philips HR2223/00', 'may-xay-sinh-to-philips-hr2223-00', 14, 10, 1590000, 1290000, 35, 24, N'Trung Quốc', N'Máy xay sinh tố Philips HR2223/00 - xay nhuyễn nhanh, đa năng, dễ tháo lắp vệ sinh.', N'Máy xay sinh tố Philips HR2223/00 chính hãng Philips, sản xuất tại Trung Quốc. Sản phẩm xay nhuyễn nhanh, đa năng, dễ tháo lắp vệ sinh. Bảo hành chính hãng 24 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Công suất": "700 W", "Dung tích cối": "1.5 lít", "Số cối": "2", "Chất liệu cối": "Nhựa", "Thương hiệu": "Philips", "Xuất xứ": "Trung Quốc", "Bảo hành": "24 tháng"}', 3060, 0, 1, '2025-09-26T22:08:49', '2026-03-16T02:23:07'),
(77, 'SHD5112', N'Máy xay sinh tố Sunhouse SHD5112', 'may-xay-sinh-to-sunhouse-shd5112', 14, 12, 590000, NULL, 27, 12, N'Trung Quốc', N'Máy xay sinh tố Sunhouse SHD5112 - xay nhuyễn nhanh, đa năng, dễ tháo lắp vệ sinh.', N'Máy xay sinh tố Sunhouse SHD5112 chính hãng Sunhouse, sản xuất tại Trung Quốc. Sản phẩm xay nhuyễn nhanh, đa năng, dễ tháo lắp vệ sinh. Bảo hành chính hãng 12 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Công suất": "350 W", "Dung tích cối": "1.25 lít", "Số cối": "2", "Chất liệu cối": "Nhựa", "Thương hiệu": "Sunhouse", "Xuất xứ": "Trung Quốc", "Bảo hành": "12 tháng"}', 619, 0, 1, '2025-09-22T09:37:32', '2026-09-20T08:06:23'),
(78, 'MX-MG5351WRA', N'Máy xay sinh tố Panasonic MX-MG5351WRA', 'may-xay-sinh-to-panasonic-mx-mg5351wra', 14, 3, 1890000, NULL, 44, 12, N'Malaysia', N'Máy xay sinh tố Panasonic MX-MG5351WRA - xay nhuyễn nhanh, đa năng, dễ tháo lắp vệ sinh.', N'Máy xay sinh tố Panasonic MX-MG5351WRA chính hãng Panasonic, sản xuất tại Malaysia. Sản phẩm xay nhuyễn nhanh, đa năng, dễ tháo lắp vệ sinh. Bảo hành chính hãng 12 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Công suất": "450 W", "Dung tích cối": "1.5 lít", "Số cối": "3", "Chất liệu cối": "Nhựa", "Thương hiệu": "Panasonic", "Xuất xứ": "Malaysia", "Bảo hành": "12 tháng"}', 2902, 0, 1, '2025-10-03T02:36:05', '2026-01-11T22:10:43'),
(79, 'BL42Q166', N'Máy xay sinh tố Tefal BL42Q166', 'may-xay-sinh-to-tefal-bl42q166', 14, 16, 1290000, 1090000, 40, 24, N'Trung Quốc', N'Máy xay sinh tố Tefal BL42Q166 - xay nhuyễn nhanh, đa năng, dễ tháo lắp vệ sinh.', N'Máy xay sinh tố Tefal BL42Q166 chính hãng Tefal, sản xuất tại Trung Quốc. Sản phẩm xay nhuyễn nhanh, đa năng, dễ tháo lắp vệ sinh. Bảo hành chính hãng 24 tháng, giao hàng và lắp đặt miễn phí tại nhà trong khu vực nội thành. Đổi trả trong 7 ngày nếu có lỗi từ nhà sản xuất.', N'{"Công suất": "600 W", "Dung tích cối": "1.5 lít", "Số cối": "2", "Chất liệu cối": "Thủy tinh", "Thương hiệu": "Tefal", "Xuất xứ": "Trung Quốc", "Bảo hành": "24 tháng"}', 976, 0, 1, '2025-09-20T00:41:48', '2026-10-04T18:34:30');
SET IDENTITY_INSERT SanPham OFF;
GO

/* ---- 5.7 HinhAnhSanPham: Hình ảnh sản phẩm (ảnh đầu tiên là ảnh chính) - 232 dòng ---- */
SET IDENTITY_INSERT HinhAnhSanPham ON;
INSERT INTO HinhAnhSanPham (MaHinhAnh, MaSanPham, DuongDanAnh, ThuTu, LaAnhChinh) VALUES
(1, 1, '/images/san-pham/tu-lanh-samsung-inverter-236-lit-rt22m4032by-sv-1.jpg', 0, 1),
(2, 1, '/images/san-pham/tu-lanh-samsung-inverter-236-lit-rt22m4032by-sv-2.jpg', 1, 0),
(3, 1, '/images/san-pham/tu-lanh-samsung-inverter-236-lit-rt22m4032by-sv-3.jpg', 2, 0),
(4, 1, '/images/san-pham/tu-lanh-samsung-inverter-236-lit-rt22m4032by-sv-4.jpg', 3, 0),
(5, 2, '/images/san-pham/tu-lanh-lg-inverter-335-lit-gn-d332bl-1.jpg', 0, 1),
(6, 2, '/images/san-pham/tu-lanh-lg-inverter-335-lit-gn-d332bl-2.jpg', 1, 0),
(7, 2, '/images/san-pham/tu-lanh-lg-inverter-335-lit-gn-d332bl-3.jpg', 2, 0),
(8, 3, '/images/san-pham/tu-lanh-panasonic-inverter-268-lit-nr-tv301vgmv-1.jpg', 0, 1),
(9, 3, '/images/san-pham/tu-lanh-panasonic-inverter-268-lit-nr-tv301vgmv-2.jpg', 1, 0),
(10, 4, '/images/san-pham/tu-lanh-toshiba-inverter-180-lit-gr-rt234we-pmv-1.jpg', 0, 1),
(11, 4, '/images/san-pham/tu-lanh-toshiba-inverter-180-lit-gr-rt234we-pmv-2.jpg', 1, 0),
(12, 5, '/images/san-pham/tu-lanh-hitachi-inverter-349-lit-r-fvy480pgv0-1.jpg', 0, 1),
(13, 5, '/images/san-pham/tu-lanh-hitachi-inverter-349-lit-r-fvy480pgv0-2.jpg', 1, 0),
(14, 6, '/images/san-pham/tu-lanh-samsung-side-by-side-inverter-655-lit-rs62r5001b4-sv-1.jpg', 0, 1),
(15, 6, '/images/san-pham/tu-lanh-samsung-side-by-side-inverter-655-lit-rs62r5001b4-sv-2.jpg', 1, 0),
(16, 6, '/images/san-pham/tu-lanh-samsung-side-by-side-inverter-655-lit-rs62r5001b4-sv-3.jpg', 2, 0),
(17, 6, '/images/san-pham/tu-lanh-samsung-side-by-side-inverter-655-lit-rs62r5001b4-sv-4.jpg', 3, 0),
(18, 7, '/images/san-pham/tu-lanh-electrolux-inverter-312-lit-etb3460k-h-1.jpg', 0, 1),
(19, 7, '/images/san-pham/tu-lanh-electrolux-inverter-312-lit-etb3460k-h-2.jpg', 1, 0),
(20, 7, '/images/san-pham/tu-lanh-electrolux-inverter-312-lit-etb3460k-h-3.jpg', 2, 0),
(21, 8, '/images/san-pham/may-giat-lg-ai-dd-inverter-10-kg-fv1410s4p-1.jpg', 0, 1),
(22, 8, '/images/san-pham/may-giat-lg-ai-dd-inverter-10-kg-fv1410s4p-2.jpg', 1, 0),
(23, 9, '/images/san-pham/may-giat-samsung-inverter-9-kg-ww90t634dle-sv-1.jpg', 0, 1),
(24, 9, '/images/san-pham/may-giat-samsung-inverter-9-kg-ww90t634dle-sv-2.jpg', 1, 0),
(25, 9, '/images/san-pham/may-giat-samsung-inverter-9-kg-ww90t634dle-sv-3.jpg', 2, 0),
(26, 10, '/images/san-pham/may-giat-panasonic-9-kg-na-f90a9drv-1.jpg', 0, 1),
(27, 10, '/images/san-pham/may-giat-panasonic-9-kg-na-f90a9drv-2.jpg', 1, 0),
(28, 11, '/images/san-pham/may-giat-toshiba-inverter-10-5-kg-aw-dum1150hv-1.jpg', 0, 1),
(29, 11, '/images/san-pham/may-giat-toshiba-inverter-10-5-kg-aw-dum1150hv-2.jpg', 1, 0),
(30, 11, '/images/san-pham/may-giat-toshiba-inverter-10-5-kg-aw-dum1150hv-3.jpg', 2, 0),
(31, 11, '/images/san-pham/may-giat-toshiba-inverter-10-5-kg-aw-dum1150hv-4.jpg', 3, 0),
(32, 12, '/images/san-pham/may-giat-electrolux-inverter-10-kg-ewf1024p5wb-1.jpg', 0, 1),
(33, 12, '/images/san-pham/may-giat-electrolux-inverter-10-kg-ewf1024p5wb-2.jpg', 1, 0),
(34, 12, '/images/san-pham/may-giat-electrolux-inverter-10-kg-ewf1024p5wb-3.jpg', 2, 0),
(35, 13, '/images/san-pham/may-giat-say-electrolux-inverter-11-kg-7-kg-eww1142q7wb-1.jpg', 0, 1),
(36, 13, '/images/san-pham/may-giat-say-electrolux-inverter-11-kg-7-kg-eww1142q7wb-2.jpg', 1, 0),
(37, 13, '/images/san-pham/may-giat-say-electrolux-inverter-11-kg-7-kg-eww1142q7wb-3.jpg', 2, 0),
(38, 13, '/images/san-pham/may-giat-say-electrolux-inverter-11-kg-7-kg-eww1142q7wb-4.jpg', 3, 0),
(39, 14, '/images/san-pham/dieu-hoa-daikin-inverter-1-hp-ftkb25zvmv-1.jpg', 0, 1),
(40, 14, '/images/san-pham/dieu-hoa-daikin-inverter-1-hp-ftkb25zvmv-2.jpg', 1, 0);
INSERT INTO HinhAnhSanPham (MaHinhAnh, MaSanPham, DuongDanAnh, ThuTu, LaAnhChinh) VALUES
(41, 14, '/images/san-pham/dieu-hoa-daikin-inverter-1-hp-ftkb25zvmv-3.jpg', 2, 0),
(42, 14, '/images/san-pham/dieu-hoa-daikin-inverter-1-hp-ftkb25zvmv-4.jpg', 3, 0),
(43, 15, '/images/san-pham/dieu-hoa-daikin-inverter-1-5-hp-ftkf35zvmv-1.jpg', 0, 1),
(44, 15, '/images/san-pham/dieu-hoa-daikin-inverter-1-5-hp-ftkf35zvmv-2.jpg', 1, 0),
(45, 16, '/images/san-pham/dieu-hoa-panasonic-inverter-1-hp-cu-cs-pu9zkh-8m-1.jpg', 0, 1),
(46, 16, '/images/san-pham/dieu-hoa-panasonic-inverter-1-hp-cu-cs-pu9zkh-8m-2.jpg', 1, 0),
(47, 16, '/images/san-pham/dieu-hoa-panasonic-inverter-1-hp-cu-cs-pu9zkh-8m-3.jpg', 2, 0),
(48, 17, '/images/san-pham/dieu-hoa-lg-dual-inverter-1-5-hp-v13win1-1.jpg', 0, 1),
(49, 17, '/images/san-pham/dieu-hoa-lg-dual-inverter-1-5-hp-v13win1-2.jpg', 1, 0),
(50, 18, '/images/san-pham/dieu-hoa-samsung-windfree-inverter-1-hp-ar10dyhzawknsv-1.jpg', 0, 1),
(51, 18, '/images/san-pham/dieu-hoa-samsung-windfree-inverter-1-hp-ar10dyhzawknsv-2.jpg', 1, 0),
(52, 18, '/images/san-pham/dieu-hoa-samsung-windfree-inverter-1-hp-ar10dyhzawknsv-3.jpg', 2, 0),
(53, 19, '/images/san-pham/dieu-hoa-toshiba-inverter-1-hp-ras-h10c4kcvg-v-1.jpg', 0, 1),
(54, 19, '/images/san-pham/dieu-hoa-toshiba-inverter-1-hp-ras-h10c4kcvg-v-2.jpg', 1, 0),
(55, 19, '/images/san-pham/dieu-hoa-toshiba-inverter-1-hp-ras-h10c4kcvg-v-3.jpg', 2, 0),
(56, 20, '/images/san-pham/dieu-hoa-casper-inverter-1-hp-gc-09is35-1.jpg', 0, 1),
(57, 20, '/images/san-pham/dieu-hoa-casper-inverter-1-hp-gc-09is35-2.jpg', 1, 0),
(58, 21, '/images/san-pham/smart-tivi-samsung-crystal-uhd-4k-55-inch-ua55du7000-1.jpg', 0, 1),
(59, 21, '/images/san-pham/smart-tivi-samsung-crystal-uhd-4k-55-inch-ua55du7000-2.jpg', 1, 0),
(60, 22, '/images/san-pham/smart-tivi-lg-4k-50-inch-50ut8050psb-1.jpg', 0, 1),
(61, 22, '/images/san-pham/smart-tivi-lg-4k-50-inch-50ut8050psb-2.jpg', 1, 0),
(62, 22, '/images/san-pham/smart-tivi-lg-4k-50-inch-50ut8050psb-3.jpg', 2, 0),
(63, 23, '/images/san-pham/google-tivi-sony-4k-55-inch-k-55s30-1.jpg', 0, 1),
(64, 23, '/images/san-pham/google-tivi-sony-4k-55-inch-k-55s30-2.jpg', 1, 0),
(65, 23, '/images/san-pham/google-tivi-sony-4k-55-inch-k-55s30-3.jpg', 2, 0),
(66, 24, '/images/san-pham/google-tivi-sony-bravia-7-mini-led-65-inch-k-65xr70-1.jpg', 0, 1),
(67, 24, '/images/san-pham/google-tivi-sony-bravia-7-mini-led-65-inch-k-65xr70-2.jpg', 1, 0),
(68, 24, '/images/san-pham/google-tivi-sony-bravia-7-mini-led-65-inch-k-65xr70-3.jpg', 2, 0),
(69, 24, '/images/san-pham/google-tivi-sony-bravia-7-mini-led-65-inch-k-65xr70-4.jpg', 3, 0),
(70, 25, '/images/san-pham/google-tivi-xiaomi-a-pro-4k-43-inch-l43ma-ssea-1.jpg', 0, 1),
(71, 25, '/images/san-pham/google-tivi-xiaomi-a-pro-4k-43-inch-l43ma-ssea-2.jpg', 1, 0),
(72, 25, '/images/san-pham/google-tivi-xiaomi-a-pro-4k-43-inch-l43ma-ssea-3.jpg', 2, 0),
(73, 26, '/images/san-pham/smart-tivi-casper-full-hd-43-inch-43fgs610-1.jpg', 0, 1),
(74, 26, '/images/san-pham/smart-tivi-casper-full-hd-43-inch-43fgs610-2.jpg', 1, 0),
(75, 26, '/images/san-pham/smart-tivi-casper-full-hd-43-inch-43fgs610-3.jpg', 2, 0),
(76, 27, '/images/san-pham/smart-tivi-lg-oled-evo-4k-55-inch-oled55c4psa-1.jpg', 0, 1),
(77, 27, '/images/san-pham/smart-tivi-lg-oled-evo-4k-55-inch-oled55c4psa-2.jpg', 1, 0),
(78, 28, '/images/san-pham/noi-com-dien-tu-panasonic-1-8-lit-sr-cl188wram-1.jpg', 0, 1),
(79, 28, '/images/san-pham/noi-com-dien-tu-panasonic-1-8-lit-sr-cl188wram-2.jpg', 1, 0),
(80, 28, '/images/san-pham/noi-com-dien-tu-panasonic-1-8-lit-sr-cl188wram-3.jpg', 2, 0);
INSERT INTO HinhAnhSanPham (MaHinhAnh, MaSanPham, DuongDanAnh, ThuTu, LaAnhChinh) VALUES
(81, 28, '/images/san-pham/noi-com-dien-tu-panasonic-1-8-lit-sr-cl188wram-4.jpg', 3, 0),
(82, 29, '/images/san-pham/noi-com-dien-sharp-1-8-lit-ks-com18v-1.jpg', 0, 1),
(83, 29, '/images/san-pham/noi-com-dien-sharp-1-8-lit-ks-com18v-2.jpg', 1, 0),
(84, 29, '/images/san-pham/noi-com-dien-sharp-1-8-lit-ks-com18v-3.jpg', 2, 0),
(85, 30, '/images/san-pham/noi-com-cao-tan-toshiba-1-8-lit-rc-18ix1pv-1.jpg', 0, 1),
(86, 30, '/images/san-pham/noi-com-cao-tan-toshiba-1-8-lit-rc-18ix1pv-2.jpg', 1, 0),
(87, 30, '/images/san-pham/noi-com-cao-tan-toshiba-1-8-lit-rc-18ix1pv-3.jpg', 2, 0),
(88, 30, '/images/san-pham/noi-com-cao-tan-toshiba-1-8-lit-rc-18ix1pv-4.jpg', 3, 0),
(89, 31, '/images/san-pham/noi-com-dien-sunhouse-1-8-lit-shd8661-1.jpg', 0, 1),
(90, 31, '/images/san-pham/noi-com-dien-sunhouse-1-8-lit-shd8661-2.jpg', 1, 0),
(91, 31, '/images/san-pham/noi-com-dien-sunhouse-1-8-lit-shd8661-3.jpg', 2, 0),
(92, 32, '/images/san-pham/noi-com-dien-tu-kangaroo-1-8-lit-kg18rc1-1.jpg', 0, 1),
(93, 32, '/images/san-pham/noi-com-dien-tu-kangaroo-1-8-lit-kg18rc1-2.jpg', 1, 0),
(94, 32, '/images/san-pham/noi-com-dien-tu-kangaroo-1-8-lit-kg18rc1-3.jpg', 2, 0),
(95, 33, '/images/san-pham/noi-com-dien-tu-philips-1-8-lit-hd4515-66-1.jpg', 0, 1),
(96, 33, '/images/san-pham/noi-com-dien-tu-philips-1-8-lit-hd4515-66-2.jpg', 1, 0),
(97, 33, '/images/san-pham/noi-com-dien-tu-philips-1-8-lit-hd4515-66-3.jpg', 2, 0),
(98, 33, '/images/san-pham/noi-com-dien-tu-philips-1-8-lit-hd4515-66-4.jpg', 3, 0),
(99, 34, '/images/san-pham/noi-chien-khong-dau-philips-6-2-lit-na221-00-1.jpg', 0, 1),
(100, 34, '/images/san-pham/noi-chien-khong-dau-philips-6-2-lit-na221-00-2.jpg', 1, 0),
(101, 35, '/images/san-pham/noi-chien-khong-dau-xiaomi-smart-air-fryer-6-5-lit-maf10-1.jpg', 0, 1),
(102, 35, '/images/san-pham/noi-chien-khong-dau-xiaomi-smart-air-fryer-6-5-lit-maf10-2.jpg', 1, 0),
(103, 35, '/images/san-pham/noi-chien-khong-dau-xiaomi-smart-air-fryer-6-5-lit-maf10-3.jpg', 2, 0),
(104, 36, '/images/san-pham/noi-chien-khong-dau-sunhouse-6-lit-shd4062-1.jpg', 0, 1),
(105, 36, '/images/san-pham/noi-chien-khong-dau-sunhouse-6-lit-shd4062-2.jpg', 1, 0),
(106, 36, '/images/san-pham/noi-chien-khong-dau-sunhouse-6-lit-shd4062-3.jpg', 2, 0),
(107, 36, '/images/san-pham/noi-chien-khong-dau-sunhouse-6-lit-shd4062-4.jpg', 3, 0),
(108, 37, '/images/san-pham/noi-chien-khong-dau-kangaroo-7-lit-kg7af1-1.jpg', 0, 1),
(109, 37, '/images/san-pham/noi-chien-khong-dau-kangaroo-7-lit-kg7af1-2.jpg', 1, 0),
(110, 38, '/images/san-pham/noi-chien-khong-dau-tefal-easy-fry-4-2-lit-ey501d15-1.jpg', 0, 1),
(111, 38, '/images/san-pham/noi-chien-khong-dau-tefal-easy-fry-4-2-lit-ey501d15-2.jpg', 1, 0),
(112, 39, '/images/san-pham/noi-chien-khong-dau-electrolux-5-lit-e6af1-520k-1.jpg', 0, 1),
(113, 39, '/images/san-pham/noi-chien-khong-dau-electrolux-5-lit-e6af1-520k-2.jpg', 1, 0),
(114, 39, '/images/san-pham/noi-chien-khong-dau-electrolux-5-lit-e6af1-520k-3.jpg', 2, 0),
(115, 40, '/images/san-pham/lo-vi-song-co-nuong-samsung-23-lit-mg23k3575as-sv-1.jpg', 0, 1),
(116, 40, '/images/san-pham/lo-vi-song-co-nuong-samsung-23-lit-mg23k3575as-sv-2.jpg', 1, 0),
(117, 41, '/images/san-pham/lo-vi-song-sharp-20-lit-r-205vn-s-1.jpg', 0, 1),
(118, 41, '/images/san-pham/lo-vi-song-sharp-20-lit-r-205vn-s-2.jpg', 1, 0),
(119, 41, '/images/san-pham/lo-vi-song-sharp-20-lit-r-205vn-s-3.jpg', 2, 0),
(120, 42, '/images/san-pham/lo-vi-song-panasonic-25-lit-nn-st34nbyue-1.jpg', 0, 1);
INSERT INTO HinhAnhSanPham (MaHinhAnh, MaSanPham, DuongDanAnh, ThuTu, LaAnhChinh) VALUES
(121, 42, '/images/san-pham/lo-vi-song-panasonic-25-lit-nn-st34nbyue-2.jpg', 1, 0),
(122, 42, '/images/san-pham/lo-vi-song-panasonic-25-lit-nn-st34nbyue-3.jpg', 2, 0),
(123, 42, '/images/san-pham/lo-vi-song-panasonic-25-lit-nn-st34nbyue-4.jpg', 3, 0),
(124, 43, '/images/san-pham/lo-vi-song-electrolux-23-lit-emm2318x-1.jpg', 0, 1),
(125, 43, '/images/san-pham/lo-vi-song-electrolux-23-lit-emm2318x-2.jpg', 1, 0),
(126, 43, '/images/san-pham/lo-vi-song-electrolux-23-lit-emm2318x-3.jpg', 2, 0),
(127, 43, '/images/san-pham/lo-vi-song-electrolux-23-lit-emm2318x-4.jpg', 3, 0),
(128, 44, '/images/san-pham/lo-vi-song-toshiba-20-lit-mw2-mm20pf-wh-1.jpg', 0, 1),
(129, 44, '/images/san-pham/lo-vi-song-toshiba-20-lit-mw2-mm20pf-wh-2.jpg', 1, 0),
(130, 44, '/images/san-pham/lo-vi-song-toshiba-20-lit-mw2-mm20pf-wh-3.jpg', 2, 0),
(131, 45, '/images/san-pham/bep-tu-don-sunhouse-shd6800-1.jpg', 0, 1),
(132, 45, '/images/san-pham/bep-tu-don-sunhouse-shd6800-2.jpg', 1, 0),
(133, 45, '/images/san-pham/bep-tu-don-sunhouse-shd6800-3.jpg', 2, 0),
(134, 46, '/images/san-pham/bep-tu-doi-kangaroo-kg499n-1.jpg', 0, 1),
(135, 46, '/images/san-pham/bep-tu-doi-kangaroo-kg499n-2.jpg', 1, 0),
(136, 46, '/images/san-pham/bep-tu-doi-kangaroo-kg499n-3.jpg', 2, 0),
(137, 46, '/images/san-pham/bep-tu-doi-kangaroo-kg499n-4.jpg', 3, 0),
(138, 47, '/images/san-pham/bep-tu-don-philips-hd4932-00-1.jpg', 0, 1),
(139, 47, '/images/san-pham/bep-tu-don-philips-hd4932-00-2.jpg', 1, 0),
(140, 48, '/images/san-pham/bep-tu-doi-am-electrolux-ehi7280bb-1.jpg', 0, 1),
(141, 48, '/images/san-pham/bep-tu-doi-am-electrolux-ehi7280bb-2.jpg', 1, 0),
(142, 49, '/images/san-pham/bep-tu-don-xiaomi-mijia-induction-cooker-mcl01m-1.jpg', 0, 1),
(143, 49, '/images/san-pham/bep-tu-don-xiaomi-mijia-induction-cooker-mcl01m-2.jpg', 1, 0),
(144, 50, '/images/san-pham/may-loc-nuoc-ro-karofi-kaq-u95-10-loi-1.jpg', 0, 1),
(145, 50, '/images/san-pham/may-loc-nuoc-ro-karofi-kaq-u95-10-loi-2.jpg', 1, 0),
(146, 50, '/images/san-pham/may-loc-nuoc-ro-karofi-kaq-u95-10-loi-3.jpg', 2, 0),
(147, 51, '/images/san-pham/may-loc-nuoc-ro-nong-lanh-karofi-kad-d66-1.jpg', 0, 1),
(148, 51, '/images/san-pham/may-loc-nuoc-ro-nong-lanh-karofi-kad-d66-2.jpg', 1, 0),
(149, 51, '/images/san-pham/may-loc-nuoc-ro-nong-lanh-karofi-kad-d66-3.jpg', 2, 0),
(150, 52, '/images/san-pham/may-loc-nuoc-hydrogen-kangaroo-kg100hq-10-loi-1.jpg', 0, 1),
(151, 52, '/images/san-pham/may-loc-nuoc-hydrogen-kangaroo-kg100hq-10-loi-2.jpg', 1, 0),
(152, 53, '/images/san-pham/may-loc-nuoc-ro-sunhouse-sha88118k-10-loi-1.jpg', 0, 1),
(153, 53, '/images/san-pham/may-loc-nuoc-ro-sunhouse-sha88118k-10-loi-2.jpg', 1, 0),
(154, 53, '/images/san-pham/may-loc-nuoc-ro-sunhouse-sha88118k-10-loi-3.jpg', 2, 0),
(155, 54, '/images/san-pham/may-loc-nuoc-xiaomi-water-purifier-h1000g-1.jpg', 0, 1),
(156, 54, '/images/san-pham/may-loc-nuoc-xiaomi-water-purifier-h1000g-2.jpg', 1, 0),
(157, 55, '/images/san-pham/may-loc-khong-khi-sharp-fp-j30e-b-1.jpg', 0, 1),
(158, 55, '/images/san-pham/may-loc-khong-khi-sharp-fp-j30e-b-2.jpg', 1, 0),
(159, 55, '/images/san-pham/may-loc-khong-khi-sharp-fp-j30e-b-3.jpg', 2, 0),
(160, 56, '/images/san-pham/may-loc-khong-khi-xiaomi-smart-air-purifier-4-lite-1.jpg', 0, 1);
INSERT INTO HinhAnhSanPham (MaHinhAnh, MaSanPham, DuongDanAnh, ThuTu, LaAnhChinh) VALUES
(161, 56, '/images/san-pham/may-loc-khong-khi-xiaomi-smart-air-purifier-4-lite-2.jpg', 1, 0),
(162, 57, '/images/san-pham/may-loc-khong-khi-philips-ac0820-20-1.jpg', 0, 1),
(163, 57, '/images/san-pham/may-loc-khong-khi-philips-ac0820-20-2.jpg', 1, 0),
(164, 57, '/images/san-pham/may-loc-khong-khi-philips-ac0820-20-3.jpg', 2, 0),
(165, 57, '/images/san-pham/may-loc-khong-khi-philips-ac0820-20-4.jpg', 3, 0),
(166, 58, '/images/san-pham/may-loc-khong-khi-samsung-ax40r3030wm-sv-1.jpg', 0, 1),
(167, 58, '/images/san-pham/may-loc-khong-khi-samsung-ax40r3030wm-sv-2.jpg', 1, 0),
(168, 58, '/images/san-pham/may-loc-khong-khi-samsung-ax40r3030wm-sv-3.jpg', 2, 0),
(169, 59, '/images/san-pham/may-loc-khong-khi-daikin-mc40uvm6-1.jpg', 0, 1),
(170, 59, '/images/san-pham/may-loc-khong-khi-daikin-mc40uvm6-2.jpg', 1, 0),
(171, 60, '/images/san-pham/quat-dung-panasonic-f-409kb-1.jpg', 0, 1),
(172, 60, '/images/san-pham/quat-dung-panasonic-f-409kb-2.jpg', 1, 0),
(173, 61, '/images/san-pham/quat-dung-thong-minh-xiaomi-smart-fan-2-1.jpg', 0, 1),
(174, 61, '/images/san-pham/quat-dung-thong-minh-xiaomi-smart-fan-2-2.jpg', 1, 0),
(175, 61, '/images/san-pham/quat-dung-thong-minh-xiaomi-smart-fan-2-3.jpg', 2, 0),
(176, 61, '/images/san-pham/quat-dung-thong-minh-xiaomi-smart-fan-2-4.jpg', 3, 0),
(177, 62, '/images/san-pham/quat-dieu-hoa-sunhouse-shd7721-1.jpg', 0, 1),
(178, 62, '/images/san-pham/quat-dieu-hoa-sunhouse-shd7721-2.jpg', 1, 0),
(179, 63, '/images/san-pham/quat-dieu-hoa-kangaroo-kg50f79-1.jpg', 0, 1),
(180, 63, '/images/san-pham/quat-dieu-hoa-kangaroo-kg50f79-2.jpg', 1, 0),
(181, 63, '/images/san-pham/quat-dieu-hoa-kangaroo-kg50f79-3.jpg', 2, 0),
(182, 64, '/images/san-pham/quat-dung-toshiba-f-lsa10-h-vn-1.jpg', 0, 1),
(183, 64, '/images/san-pham/quat-dung-toshiba-f-lsa10-h-vn-2.jpg', 1, 0),
(184, 64, '/images/san-pham/quat-dung-toshiba-f-lsa10-h-vn-3.jpg', 2, 0),
(185, 65, '/images/san-pham/quat-treo-tuong-sharp-pj-w40rv-1.jpg', 0, 1),
(186, 65, '/images/san-pham/quat-treo-tuong-sharp-pj-w40rv-2.jpg', 1, 0),
(187, 66, '/images/san-pham/robot-hut-bui-lau-nha-xiaomi-robot-vacuum-s20-1.jpg', 0, 1),
(188, 66, '/images/san-pham/robot-hut-bui-lau-nha-xiaomi-robot-vacuum-s20-2.jpg', 1, 0),
(189, 67, '/images/san-pham/may-hut-bui-khong-day-samsung-bespoke-jet-vs20a95823w-1.jpg', 0, 1),
(190, 67, '/images/san-pham/may-hut-bui-khong-day-samsung-bespoke-jet-vs20a95823w-2.jpg', 1, 0),
(191, 67, '/images/san-pham/may-hut-bui-khong-day-samsung-bespoke-jet-vs20a95823w-3.jpg', 2, 0),
(192, 67, '/images/san-pham/may-hut-bui-khong-day-samsung-bespoke-jet-vs20a95823w-4.jpg', 3, 0),
(193, 68, '/images/san-pham/may-hut-bui-cam-tay-philips-xc3133-01-1.jpg', 0, 1),
(194, 68, '/images/san-pham/may-hut-bui-cam-tay-philips-xc3133-01-2.jpg', 1, 0),
(195, 68, '/images/san-pham/may-hut-bui-cam-tay-philips-xc3133-01-3.jpg', 2, 0),
(196, 68, '/images/san-pham/may-hut-bui-cam-tay-philips-xc3133-01-4.jpg', 3, 0),
(197, 69, '/images/san-pham/may-hut-bui-electrolux-z1231-1.jpg', 0, 1),
(198, 69, '/images/san-pham/may-hut-bui-electrolux-z1231-2.jpg', 1, 0),
(199, 69, '/images/san-pham/may-hut-bui-electrolux-z1231-3.jpg', 2, 0),
(200, 69, '/images/san-pham/may-hut-bui-electrolux-z1231-4.jpg', 3, 0);
INSERT INTO HinhAnhSanPham (MaHinhAnh, MaSanPham, DuongDanAnh, ThuTu, LaAnhChinh) VALUES
(201, 70, '/images/san-pham/may-hut-bui-hitachi-cv-bm16-1.jpg', 0, 1),
(202, 70, '/images/san-pham/may-hut-bui-hitachi-cv-bm16-2.jpg', 1, 0),
(203, 70, '/images/san-pham/may-hut-bui-hitachi-cv-bm16-3.jpg', 2, 0),
(204, 71, '/images/san-pham/may-hut-bui-panasonic-mc-cl573an49-1.jpg', 0, 1),
(205, 71, '/images/san-pham/may-hut-bui-panasonic-mc-cl573an49-2.jpg', 1, 0),
(206, 71, '/images/san-pham/may-hut-bui-panasonic-mc-cl573an49-3.jpg', 2, 0),
(207, 72, '/images/san-pham/binh-nong-lanh-ariston-20-lit-sl2-20-rs-2-5-fe-1.jpg', 0, 1),
(208, 72, '/images/san-pham/binh-nong-lanh-ariston-20-lit-sl2-20-rs-2-5-fe-2.jpg', 1, 0),
(209, 73, '/images/san-pham/binh-nong-lanh-ariston-30-lit-an2-30-lux-2-5-fe-1.jpg', 0, 1),
(210, 73, '/images/san-pham/binh-nong-lanh-ariston-30-lit-an2-30-lux-2-5-fe-2.jpg', 1, 0),
(211, 74, '/images/san-pham/binh-nong-lanh-panasonic-15-lit-dh-15hbmvw-1.jpg', 0, 1),
(212, 74, '/images/san-pham/binh-nong-lanh-panasonic-15-lit-dh-15hbmvw-2.jpg', 1, 0),
(213, 74, '/images/san-pham/binh-nong-lanh-panasonic-15-lit-dh-15hbmvw-3.jpg', 2, 0),
(214, 74, '/images/san-pham/binh-nong-lanh-panasonic-15-lit-dh-15hbmvw-4.jpg', 3, 0),
(215, 75, '/images/san-pham/binh-nong-lanh-kangaroo-30-lit-kg69a3-1.jpg', 0, 1),
(216, 75, '/images/san-pham/binh-nong-lanh-kangaroo-30-lit-kg69a3-2.jpg', 1, 0),
(217, 75, '/images/san-pham/binh-nong-lanh-kangaroo-30-lit-kg69a3-3.jpg', 2, 0),
(218, 76, '/images/san-pham/may-xay-sinh-to-philips-hr2223-00-1.jpg', 0, 1),
(219, 76, '/images/san-pham/may-xay-sinh-to-philips-hr2223-00-2.jpg', 1, 0),
(220, 76, '/images/san-pham/may-xay-sinh-to-philips-hr2223-00-3.jpg', 2, 0),
(221, 76, '/images/san-pham/may-xay-sinh-to-philips-hr2223-00-4.jpg', 3, 0),
(222, 77, '/images/san-pham/may-xay-sinh-to-sunhouse-shd5112-1.jpg', 0, 1),
(223, 77, '/images/san-pham/may-xay-sinh-to-sunhouse-shd5112-2.jpg', 1, 0),
(224, 77, '/images/san-pham/may-xay-sinh-to-sunhouse-shd5112-3.jpg', 2, 0),
(225, 77, '/images/san-pham/may-xay-sinh-to-sunhouse-shd5112-4.jpg', 3, 0),
(226, 78, '/images/san-pham/may-xay-sinh-to-panasonic-mx-mg5351wra-1.jpg', 0, 1),
(227, 78, '/images/san-pham/may-xay-sinh-to-panasonic-mx-mg5351wra-2.jpg', 1, 0),
(228, 78, '/images/san-pham/may-xay-sinh-to-panasonic-mx-mg5351wra-3.jpg', 2, 0),
(229, 78, '/images/san-pham/may-xay-sinh-to-panasonic-mx-mg5351wra-4.jpg', 3, 0),
(230, 79, '/images/san-pham/may-xay-sinh-to-tefal-bl42q166-1.jpg', 0, 1),
(231, 79, '/images/san-pham/may-xay-sinh-to-tefal-bl42q166-2.jpg', 1, 0),
(232, 79, '/images/san-pham/may-xay-sinh-to-tefal-bl42q166-3.jpg', 2, 0);
SET IDENTITY_INSERT HinhAnhSanPham OFF;
GO

/* ---- 5.8 NhaCungCap: Nhà cung cấp - 8 dòng ---- */
SET IDENTITY_INSERT NhaCungCap ON;
INSERT INTO NhaCungCap (MaNhaCungCap, TenNhaCungCap, NguoiLienHe, SoDienThoai, Email, DiaChi, MaSoThue, TrangThai) VALUES
(1, N'Công ty TNHH Phân phối Điện máy Phương Nam', N'Nguyễn Thành Công', '02838123456', 'kinhdoanh@dienmayphuongnam.vn', N'125 Cộng Hòa, Phường Tân Sơn Nhất, TP. Hồ Chí Minh', '0312345678', 1),
(2, N'Công ty CP Thiết bị Gia dụng Sao Việt', N'Trần Thị Mai', '02437654321', 'banhang@saovietgiadung.vn', N'88 Trần Duy Hưng, Phường Yên Hòa, Hà Nội', '0109876543', 1),
(3, N'Công ty TNHH TM DV Điện lạnh Hòa Bình', N'Lê Văn Hòa', '02923812345', 'lienhe@dienlanhhoabinh.vn', N'45 Nguyễn Văn Cừ, Phường An Bình, TP. Cần Thơ', '1801234567', 1),
(4, N'Công ty CP Phân phối Hoàng Long', N'Phạm Minh Long', '02363567890', 'sales@hoanglongdistribution.vn', N'210 Nguyễn Văn Linh, Phường Thanh Khê, TP. Đà Nẵng', '0401234567', 1),
(5, N'Công ty TNHH Gia dụng Minh Phát', N'Võ Thị Phương', '02839876543', 'order@minhphat.com.vn', N'56 Lũy Bán Bích, Phường Tân Phú, TP. Hồ Chí Minh', '0315556677', 1),
(6, N'Công ty TNHH XNK Đông Á', N'Đặng Quốc Bảo', '02253789012', 'xnk@dongaimport.vn', N'18 Lạch Tray, Phường Ngô Quyền, TP. Hải Phòng', '0201122334', 1),
(7, N'Công ty CP Điện tử Tân Phát', N'Huỳnh Tấn Phát', '02838456789', 'info@dientutanphat.vn', N'300 Điện Biên Phủ, Phường Bàn Cờ, TP. Hồ Chí Minh', '0317788990', 1),
(8, N'Công ty TNHH Thiết bị Nhà bếp An Khang', N'Bùi Thị Khánh', '02436789123', 'cskh@nhabepankhang.vn', N'72 Nguyễn Trãi, Phường Thanh Xuân, Hà Nội', '0105544332', 1);
SET IDENTITY_INSERT NhaCungCap OFF;
GO

/* ---- 5.9 PhieuNhap: Phiếu nhập kho (đầu kỳ 10/2025 + nhập bổ sung) - 24 dòng ---- */
SET IDENTITY_INSERT PhieuNhap ON;
INSERT INTO PhieuNhap (MaPhieuNhap, MaNhaCungCap, MaTaiKhoan, NgayNhap, GhiChu) VALUES
(1, 1, 4, '2025-10-17T15:38:42', N'Nhập hàng đầu kỳ khai trương cửa hàng'),
(2, 2, 6, '2025-10-22T06:24:08', N'Nhập hàng đầu kỳ khai trương cửa hàng'),
(3, 3, 3, '2025-10-26T03:53:06', N'Nhập hàng đầu kỳ khai trương cửa hàng'),
(4, 4, 1, '2025-10-26T14:36:54', N'Nhập hàng đầu kỳ khai trương cửa hàng'),
(5, 5, 6, '2025-10-26T14:41:26', N'Nhập hàng đầu kỳ khai trương cửa hàng'),
(6, 6, 3, '2025-10-27T04:05:46', N'Nhập hàng đầu kỳ khai trương cửa hàng'),
(7, 7, 5, '2025-10-27T09:15:48', N'Nhập hàng đầu kỳ khai trương cửa hàng'),
(8, 8, 6, '2025-10-29T20:10:35', N'Nhập hàng đầu kỳ khai trương cửa hàng'),
(9, 3, 6, '2026-01-11T22:10:43', N'Bổ sung tồn kho định kỳ'),
(10, 8, 6, '2026-03-02T21:35:03', N'Bổ sung tồn kho định kỳ'),
(11, 6, 6, '2026-03-05T02:58:49', N'Bổ sung tồn kho định kỳ'),
(12, 2, 3, '2026-03-16T02:23:07', N'Nhập hàng chuẩn bị mùa cao điểm'),
(13, 7, 5, '2026-03-20T19:54:18', N'Nhập theo đơn đặt trước của khách'),
(14, 3, 1, '2026-04-04T05:30:14', N'Nhập bổ sung hàng bán chạy'),
(15, 2, 3, '2026-04-16T17:05:46', N'Bổ sung tồn kho định kỳ'),
(16, 4, 6, '2026-04-19T18:39:35', N'Nhập bổ sung hàng bán chạy'),
(17, 7, 4, '2026-07-27T12:39:33', N'Nhập bổ sung hàng bán chạy'),
(18, 2, 1, '2026-08-12T18:10:51', N'Nhập theo đơn đặt trước của khách'),
(19, 5, 1, '2026-08-29T05:36:34', N'Nhập theo đơn đặt trước của khách'),
(20, 7, 4, '2026-09-08T04:41:42', N'Nhập hàng chuẩn bị mùa cao điểm'),
(21, 4, 3, '2026-09-20T08:06:23', N'Bổ sung tồn kho định kỳ'),
(22, 3, 1, '2026-10-03T00:10:29', N'Bổ sung tồn kho định kỳ'),
(23, 8, 6, '2026-10-04T18:34:30', N'Nhập theo đơn đặt trước của khách'),
(24, 6, 4, '2026-10-08T21:07:45', N'Nhập bổ sung hàng bán chạy');
SET IDENTITY_INSERT PhieuNhap OFF;
GO

/* ---- 5.10 ChiTietPhieuNhap: Chi tiết phiếu nhập - 152 dòng ---- */
INSERT INTO ChiTietPhieuNhap (MaPhieuNhap, MaSanPham, SoLuong, GiaNhap) VALUES
(1, 1, 37, 5230000),
(1, 6, 3, 17360000),
(1, 7, 17, 7790000),
(1, 9, 48, 8850000),
(1, 12, 40, 8540000),
(1, 13, 23, 14650000),
(1, 18, 25, 7050000),
(1, 20, 20, 4920000),
(1, 21, 32, 10640000),
(1, 26, 3, 4320000),
(1, 39, 26, 1770000),
(1, 40, 38, 2510000),
(1, 43, 17, 1670000),
(1, 48, 54, 10710000),
(1, 58, 19, 4000000),
(1, 67, 35, 11880000),
(1, 69, 30, 1940000),
(2, 2, 16, 8100000),
(2, 8, 18, 9730000),
(2, 17, 20, 8750000),
(2, 22, 27, 8210000),
(2, 27, 13, 25390000),
(2, 33, 8, 1480000),
(2, 34, 16, 2320000),
(2, 47, 26, 1060000),
(2, 57, 30, 3140000),
(2, 68, 11, 3560000),
(2, 76, 21, 1300000),
(3, 3, 5, 10160000),
(3, 10, 18, 5220000),
(3, 16, 10, 8390000),
(3, 25, 10, 5930000),
(3, 28, 20, 2040000),
(3, 35, 14, 1720000),
(3, 42, 10, 2220000),
(3, 49, 31, 940000),
(3, 54, 1, 7470000),
(3, 56, 23, 2790000),
(3, 60, 10, 1850000),
(3, 61, 7, 1370000);
INSERT INTO ChiTietPhieuNhap (MaPhieuNhap, MaSanPham, SoLuong, GiaNhap) VALUES
(3, 66, 34, 4860000),
(3, 71, 27, 2910000),
(3, 74, 29, 2670000),
(3, 78, 26, 1460000),
(4, 23, 29, 13880000),
(4, 24, 2, 28270000),
(4, 31, 28, 550000),
(4, 36, 25, 1190000),
(4, 45, 13, 690000),
(4, 53, 12, 4000000),
(4, 62, 14, 2450000),
(4, 77, 18, 470000),
(5, 4, 3, 4370000),
(5, 11, 21, 6370000),
(5, 19, 32, 7370000),
(5, 30, 17, 3790000),
(5, 32, 12, 1020000),
(5, 37, 40, 1420000),
(5, 44, 22, 1220000),
(5, 46, 34, 4430000),
(5, 52, 45, 6990000),
(5, 63, 3, 3000000),
(5, 64, 17, 1180000),
(5, 75, 8, 2080000),
(6, 29, 15, 950000),
(6, 41, 2, 1290000),
(6, 50, 16, 6520000),
(6, 51, 16, 7430000),
(6, 55, 18, 2440000),
(6, 65, 19, 810000),
(7, 14, 21, 8070000),
(7, 15, 4, 12270000),
(7, 59, 2, 5370000),
(7, 72, 19, 2550000),
(7, 73, 10, 3630000),
(8, 5, 13, 12110000),
(8, 38, 10, 1980000),
(8, 70, 1, 2440000),
(8, 79, 24, 960000),
(9, 3, 4, 10160000);
INSERT INTO ChiTietPhieuNhap (MaPhieuNhap, MaSanPham, SoLuong, GiaNhap) VALUES
(9, 16, 7, 8390000),
(9, 42, 6, 2220000),
(9, 60, 6, 1840000),
(9, 61, 5, 1370000),
(9, 71, 18, 2910000),
(9, 78, 18, 1450000),
(10, 5, 2, 12130000),
(10, 38, 5, 1970000),
(10, 79, 10, 980000),
(11, 29, 8, 970000),
(11, 51, 5, 7430000),
(12, 2, 4, 8090000),
(12, 8, 5, 9740000),
(12, 22, 18, 8230000),
(12, 27, 5, 25410000),
(12, 47, 18, 1050000),
(12, 76, 14, 1320000),
(13, 14, 3, 8060000),
(13, 59, 1, 5380000),
(13, 72, 2, 2540000),
(13, 73, 2, 3630000),
(14, 28, 13, 2040000),
(14, 74, 20, 2670000),
(15, 2, 3, 8120000),
(15, 8, 7, 9730000),
(15, 17, 14, 8760000),
(15, 34, 5, 2340000),
(15, 68, 7, 3560000),
(16, 23, 8, 13900000),
(16, 31, 12, 570000),
(16, 36, 4, 1210000),
(16, 45, 8, 690000),
(16, 62, 6, 2450000),
(16, 77, 9, 490000),
(17, 14, 2, 8070000),
(17, 72, 6, 2540000),
(17, 73, 1, 3640000),
(18, 2, 4, 8120000),
(18, 27, 4, 25380000),
(18, 33, 5, 1500000);
INSERT INTO ChiTietPhieuNhap (MaPhieuNhap, MaSanPham, SoLuong, GiaNhap) VALUES
(18, 34, 5, 2310000),
(18, 57, 20, 3140000),
(19, 19, 22, 7360000),
(19, 30, 12, 3780000),
(19, 32, 8, 1020000),
(19, 44, 15, 1220000),
(19, 64, 12, 1170000),
(19, 75, 5, 2080000),
(20, 14, 9, 8070000),
(20, 15, 2, 12290000),
(20, 72, 5, 2550000),
(20, 73, 4, 3630000),
(21, 23, 11, 13890000),
(21, 24, 1, 28270000),
(21, 31, 6, 560000),
(21, 36, 13, 1200000),
(21, 53, 8, 4000000),
(21, 62, 4, 2450000),
(21, 77, 3, 470000),
(22, 25, 6, 5950000),
(22, 49, 21, 950000),
(22, 66, 23, 4860000),
(23, 5, 6, 12110000),
(23, 38, 2, 1980000),
(23, 70, 1, 2440000),
(23, 79, 6, 980000),
(24, 29, 2, 960000),
(24, 41, 2, 1310000),
(24, 50, 11, 6540000),
(24, 51, 5, 7450000),
(24, 55, 12, 2450000),
(24, 65, 12, 830000);
GO

/* ---- 5.11 KhuyenMai: Mã khuyến mãi (DaSuDung = số đơn chưa hủy đã dùng mã) - 10 dòng ---- */
SET IDENTITY_INSERT KhuyenMai ON;
INSERT INTO KhuyenMai (MaKhuyenMai, MaCode, TenKhuyenMai, MoTa, LoaiGiam, GiaTriGiam, GiamToiDa, DonHangToiThieu, SoLuong, DaSuDung, NgayBatDau, NgayKetThuc, TrangThai, NgayTao) VALUES
(1, 'CHAOBANMOI', N'Chào bạn mới - giảm 5%', N'Giảm 5% tối đa 200.000đ cho đơn từ 1.000.000đ', 'PhanTram', 5, 200000, 1000000, 500, 20, '2025-11-01T00:00:00', '2026-12-31T23:59:59', 1, '2025-10-25T00:00:00'),
(2, 'GIAM50K', N'Giảm 50.000đ', N'Giảm 50.000đ cho đơn từ 500.000đ', 'SoTien', 50000, NULL, 500000, 1000, 9, '2025-11-01T00:00:00', '2026-12-31T23:59:59', 1, '2025-10-28T00:00:00'),
(3, 'GIAM100K', N'Giảm 100.000đ', N'Giảm 100.000đ cho đơn từ 2.000.000đ', 'SoTien', 100000, NULL, 2000000, 300, 5, '2025-11-01T00:00:00', '2026-06-30T23:59:59', 1, '2025-10-24T00:00:00'),
(4, 'BLACKFRIDAY25', N'Black Friday 2025', N'Giảm 15% tối đa 1.500.000đ cho đơn từ 5.000.000đ', 'PhanTram', 15, 1500000, 5000000, 100, 0, '2025-11-25T00:00:00', '2025-11-30T23:59:59', 1, '2025-11-22T00:00:00'),
(5, 'TET2026', N'Sắm Tết Bính Ngọ 2026', N'Giảm 10% tối đa 500.000đ cho đơn từ 3.000.000đ', 'PhanTram', 10, 500000, 3000000, 200, 5, '2026-01-15T00:00:00', '2026-02-28T23:59:59', 1, '2026-01-08T00:00:00'),
(6, 'HE2026', N'Mùa hè mát lạnh 2026', N'Giảm 8% tối đa 1.000.000đ cho đơn từ 5.000.000đ', 'PhanTram', 8, 1000000, 5000000, 150, 8, '2026-05-01T00:00:00', '2026-08-31T23:59:59', 1, '2026-04-22T00:00:00'),
(7, 'THANG9', N'Ưu đãi tháng 9', N'Giảm 300.000đ cho đơn từ 4.000.000đ', 'SoTien', 300000, NULL, 4000000, 80, 2, '2026-09-01T00:00:00', '2026-09-30T23:59:59', 1, '2026-08-25T00:00:00'),
(8, 'SALE1010', N'Siêu sale 10.10', N'Giảm 10% tối đa 300.000đ cho đơn từ 1.500.000đ', 'PhanTram', 10, 300000, 1500000, 100, 1, '2026-10-08T00:00:00', '2026-10-12T23:59:59', 1, '2026-10-01T00:00:00'),
(9, 'NOIBO20', N'Ưu đãi nội bộ nhân viên', N'Giảm 20% tối đa 2.000.000đ - đang tạm khóa', 'PhanTram', 20, 2000000, 0, 50, 0, '2026-01-01T00:00:00', '2026-12-31T23:59:59', 0, '2025-12-23T00:00:00'),
(10, 'TET2027', N'Sắm Tết Đinh Mùi 2027', N'Giảm 12% tối đa 800.000đ cho đơn từ 3.000.000đ - chưa bắt đầu', 'PhanTram', 12, 800000, 3000000, 300, 0, '2027-01-20T00:00:00', '2027-02-20T23:59:59', 1, '2026-10-15T09:00:00');
SET IDENTITY_INSERT KhuyenMai OFF;
GO

/* ---- 5.12 DonHang: Đơn hàng 11/2025 - 10/2026 (TongTienHang = tổng ChiTietDonHang) - 197 dòng ---- */
SET IDENTITY_INSERT DonHang ON;
INSERT INTO DonHang (MaDonHang, MaTaiKhoan, MaKhuyenMai, TenNguoiNhan, SoDienThoaiNhan, DiaChiGiaoHang, NgayDat, TongTienHang, PhiVanChuyen, TienGiam, PhuongThucThanhToan, TrangThaiThanhToan, TrangThai, GhiChu, LyDoHuy, NgayCapNhat) VALUES
(1, 12, NULL, N'Đinh Thu Trang', '0978665167', N'132 Trần Phú, Phường Biên Hòa, Đồng Nai', '2025-11-03T20:01:30', 21980000, 0, 0, 'COD', 'DaThanhToan', 'DaGiao', N'Giao buổi tối sau 18h', NULL, '2025-11-06T03:02:30'),
(2, 14, NULL, N'Nguyễn Thành Dũng', '0362774786', N'100/2 Hẻm 198 Trần Phú, Phường Đống Đa, Hà Nội', '2025-11-04T09:28:26', 3990000, 0, 0, 'COD', 'DaThanhToan', 'DaGiao', NULL, NULL, '2025-11-07T13:08:26'),
(3, 8, NULL, N'Hoàng Ngọc Thảo', '0960143417', N'43/23 Hẻm 260 Hai Bà Trưng, Phường Nha Trang, Khánh Hòa', '2025-11-06T08:25:13', 16160000, 0, 0, 'COD', 'DaThanhToan', 'DaGiao', N'Giao cuối tuần', NULL, '2025-11-08T04:29:13'),
(4, 7, NULL, N'Đỗ Tuấn Hiếu', '0346699615', N'82/19 Hẻm 241 Lý Thường Kiệt, Phường Cái Răng, TP. Cần Thơ', '2025-11-06T21:50:24', 8490000, 0, 0, 'ChuyenKhoan', 'DaThanhToan', 'DaGiao', N'Lắp đặt giúp mình nhé', NULL, '2025-11-08T21:51:24'),
(5, 15, NULL, N'Ngô Thị Hương', '0913341093', N'48/12 Hẻm 161 3 Tháng 2, Phường Bến Thành, TP. Hồ Chí Minh', '2025-11-08T09:06:44', 8980000, 0, 0, 'COD', 'DaThanhToan', 'DaGiao', N'Giao buổi tối sau 18h', NULL, '2025-11-09T05:40:44'),
(6, 12, NULL, N'Đinh Thu Trang', '0978665167', N'132 Trần Phú, Phường Biên Hòa, Đồng Nai', '2025-11-09T11:55:44', 8990000, 0, 0, 'VNPay', 'DaThanhToan', 'DaGiao', NULL, NULL, '2025-11-12T13:48:44'),
(7, 17, NULL, N'Vũ Đức Nhân', '0778709841', N'103 Cách Mạng Tháng Tám, Phường An Bình, TP. Cần Thơ', '2025-11-10T11:35:19', 12990000, 0, 0, 'VNPay', 'DaThanhToan', 'DaGiao', N'Giao cuối tuần', NULL, '2025-11-13T04:10:19'),
(8, 20, NULL, N'Trần Thị Tiên', '0906581266', N'370 Nguyễn Trãi, Phường Sơn Trà, TP. Đà Nẵng', '2025-11-13T19:42:21', 18270000, 0, 0, 'COD', 'DaThanhToan', 'DaGiao', N'Cần xuất hóa đơn VAT', NULL, '2025-11-17T09:08:21'),
(9, 20, NULL, N'Trần Thị Tiên', '0906581266', N'370 Nguyễn Trãi, Phường Sơn Trà, TP. Đà Nẵng', '2025-11-16T21:05:10', 590000, 30000, 0, 'COD', 'DaThanhToan', 'DaGiao', NULL, NULL, '2025-11-18T06:00:10'),
(10, 17, NULL, N'Vũ Đức Nhân', '0778709841', N'103 Cách Mạng Tháng Tám, Phường An Bình, TP. Cần Thơ', '2025-11-16T21:28:02', 6290000, 0, 0, 'COD', 'ChuaThanhToan', 'DaHuy', NULL, N'Khách từ chối nhận hàng khi giao', '2025-11-17T05:43:02'),
(11, 8, NULL, N'Hoàng Ngọc Thảo', '0960143417', N'Tầng 7, Tòa nhà văn phòng, 44 Phan Đình Phùng, Phường Nha Trang, Khánh Hòa', '2025-11-22T08:08:17', 9990000, 0, 0, 'COD', 'DaThanhToan', 'DaGiao', NULL, NULL, '2025-11-24T08:40:17'),
(12, 7, NULL, N'Đỗ Tuấn Hiếu', '0346699615', N'82/19 Hẻm 241 Lý Thường Kiệt, Phường Cái Răng, TP. Cần Thơ', '2025-11-23T08:35:12', 5490000, 0, 0, 'COD', 'DaThanhToan', 'DaGiao', NULL, NULL, '2025-11-25T14:48:12'),
(13, 22, 2, N'Dương Văn Khang', '0987795249', N'Tầng 19, Tòa nhà văn phòng, 172 3 Tháng 2, Phường Bàn Cờ, TP. Hồ Chí Minh', '2025-11-23T15:16:41', 14980000, 0, 50000, 'ChuyenKhoan', 'DaThanhToan', 'DaGiao', NULL, NULL, '2025-11-25T10:21:41'),
(14, 7, NULL, N'Đặng Thu Trang', '0812271781', N'352 Pasteur, Phường Ninh Kiều, TP. Cần Thơ', '2025-11-24T15:45:10', 2390000, 0, 0, 'COD', 'DaThanhToan', 'DaGiao', N'Giao cuối tuần', NULL, '2025-11-26T21:10:10'),
(15, 22, NULL, N'Dương Văn Khang', '0987795249', N'Tầng 19, Tòa nhà văn phòng, 172 3 Tháng 2, Phường Bàn Cờ, TP. Hồ Chí Minh', '2025-11-27T09:18:23', 22480000, 0, 0, 'COD', 'ChuaThanhToan', 'DaHuy', NULL, N'Khách hàng không nghe máy sau 3 lần liên hệ xác nhận', '2025-11-27T14:15:23'),
(16, 15, NULL, N'Ngô Thị Hương', '0913341093', N'48/12 Hẻm 161 3 Tháng 2, Phường Bến Thành, TP. Hồ Chí Minh', '2025-11-27T15:03:23', 5980000, 0, 0, 'COD', 'DaThanhToan', 'DaGiao', N'Giao cuối tuần', NULL, '2025-11-30T10:56:23'),
(17, 18, 1, N'Võ Gia Vinh', '0889897707', N'17/15 Hẻm 173 Nguyễn Thị Minh Khai, Phường Đống Đa, Hà Nội', '2025-12-06T13:29:14', 2890000, 0, 145000, 'ChuyenKhoan', 'DaThanhToan', 'DaGiao', N'Giao cuối tuần', NULL, '2025-12-08T08:05:14'),
(18, 15, NULL, N'Ngô Thị Hương', '0913341093', N'48/12 Hẻm 161 3 Tháng 2, Phường Bến Thành, TP. Hồ Chí Minh', '2025-12-07T14:12:49', 14480000, 0, 0, 'COD', 'DaThanhToan', 'DaGiao', NULL, NULL, '2025-12-10T15:43:49'),
(19, 15, NULL, N'Ngô Thị Hương', '0913341093', N'48/12 Hẻm 161 3 Tháng 2, Phường Bến Thành, TP. Hồ Chí Minh', '2025-12-14T19:34:48', 1390000, 0, 0, 'COD', 'DaThanhToan', 'DaGiao', NULL, NULL, '2025-12-17T22:51:48'),
(20, 15, 3, N'Ngô Thị Hương', '0913341093', N'Tầng 3, Tòa nhà văn phòng, 60 Hai Bà Trưng, Phường Phú Nhuận, TP. Hồ Chí Minh', '2025-12-15T11:47:30', 3990000, 0, 100000, 'ChuyenKhoan', 'DaThanhToan', 'DaGiao', N'Giao cuối tuần', NULL, '2025-12-18T11:33:30'),
(21, 26, NULL, N'Phạm Bảo Phương', '0938549068', N'355 Lê Duẩn, Phường Hồng Bàng, TP. Hải Phòng', '2025-12-17T20:37:53', 8990000, 0, 0, 'COD', 'DaThanhToan', 'DaGiao', NULL, NULL, '2025-12-19T14:52:53'),
(22, 15, NULL, N'Ngô Thị Hương', '0913341093', N'48/12 Hẻm 161 3 Tháng 2, Phường Bến Thành, TP. Hồ Chí Minh', '2025-12-19T22:25:43', 29480000, 0, 0, 'COD', 'DaThanhToan', 'DaGiao', NULL, NULL, '2025-12-21T23:58:43'),
(23, 25, NULL, N'Phan Hữu Đạt', '0798453026', N'32 Hai Bà Trưng, Phường Sơn Trà, TP. Đà Nẵng', '2025-12-21T11:39:56', 7280000, 0, 0, 'COD', 'DaThanhToan', 'DaGiao', NULL, NULL, '2025-12-23T06:47:56'),
(24, 9, NULL, N'Võ Hữu Nhân', '0842437407', N'20/21 Hẻm 173 Cách Mạng Tháng Tám, Phường Bình Thủy, TP. Cần Thơ', '2025-12-21T14:37:31', 8990000, 0, 0, 'COD', 'DaThanhToan', 'DaGiao', N'Giao buổi tối sau 18h', NULL, '2025-12-24T02:50:31'),
(25, 26, 2, N'Phạm Bảo Phương', '0938549068', N'355 Lê Duẩn, Phường Hồng Bàng, TP. Hải Phòng', '2025-12-24T19:59:53', 18680000, 0, 50000, 'COD', 'DaThanhToan', 'DaGiao', N'Giao cuối tuần', NULL, '2025-12-28T14:34:53'),
(26, 24, NULL, N'Phan Hồng Giang', '0326196013', N'45/9 Hẻm 242 Nguyễn Trãi, Phường Long Biên, Hà Nội', '2025-12-24T20:27:16', 32990000, 0, 0, 'COD', 'DaThanhToan', 'DaGiao', NULL, NULL, '2025-12-25T16:47:16'),
(27, 25, 1, N'Phan Hữu Đạt', '0798453026', N'32 Hai Bà Trưng, Phường Sơn Trà, TP. Đà Nẵng', '2025-12-26T12:42:19', 10170000, 0, 200000, 'VNPay', 'DaThanhToan', 'DaGiao', NULL, NULL, '2025-12-30T02:50:19'),
(28, 13, NULL, N'Dương Bảo Hương', '0828427088', N'119/13 Hẻm 139 Pasteur, Phường Hải Châu, TP. Đà Nẵng', '2025-12-28T15:27:35', 8490000, 0, 0, 'MoMo', 'DaThanhToan', 'DaGiao', N'Cần xuất hóa đơn VAT', NULL, '2025-12-31T21:22:35'),
(29, 25, NULL, N'Phan Hữu Đạt', '0798453026', N'32 Hai Bà Trưng, Phường Sơn Trà, TP. Đà Nẵng', '2025-12-29T20:49:13', 20180000, 0, 0, 'VNPay', 'DaThanhToan', 'DaGiao', NULL, NULL, '2026-01-01T19:29:13'),
(30, 28, 1, N'Phạm Thu Xuân', '0912234541', N'412 Nguyễn Trãi, Phường Hoàn Kiếm, Hà Nội', '2026-01-01T13:00:39', 11990000, 0, 200000, 'MoMo', 'DaThanhToan', 'DaGiao', N'Lắp đặt giúp mình nhé', NULL, '2026-01-05T01:10:39'),
(31, 20, 2, N'Trần Thị Tiên', '0906581266', N'370 Nguyễn Trãi, Phường Sơn Trà, TP. Đà Nẵng', '2026-01-05T13:35:00', 3590000, 0, 50000, 'COD', 'DaThanhToan', 'DaGiao', NULL, NULL, '2026-01-06T23:16:00'),
(32, 19, NULL, N'Vũ Anh Quân', '0961746671', N'449 Nguyễn Thị Minh Khai, Phường Gò Vấp, TP. Hồ Chí Minh', '2026-01-06T13:26:51', 1180000, 0, 0, 'COD', 'DaThanhToan', 'DaGiao', NULL, NULL, '2026-01-08T03:21:51'),
(33, 31, 3, N'Hồ Thu Chi', '0796044102', N'Tầng 6, Tòa nhà văn phòng, 89 Nguyễn Thị Minh Khai, Phường Cầu Giấy, Hà Nội', '2026-01-08T14:03:33', 9980000, 0, 100000, 'COD', 'DaThanhToan', 'DaGiao', N'Gọi trước khi giao 30 phút', NULL, '2026-01-10T21:29:33'),
(34, 15, NULL, N'Ngô Thị Hương', '0913341093', N'Tầng 3, Tòa nhà văn phòng, 60 Hai Bà Trưng, Phường Phú Nhuận, TP. Hồ Chí Minh', '2026-01-08T22:06:31', 12580000, 0, 0, 'COD', 'DaThanhToan', 'DaGiao', NULL, NULL, '2026-01-11T19:09:31'),
(35, 24, 1, N'Phan Hồng Giang', '0326196013', N'45/9 Hẻm 242 Nguyễn Trãi, Phường Long Biên, Hà Nội', '2026-01-09T21:24:08', 16760000, 0, 200000, 'ChuyenKhoan', 'DaThanhToan', 'DaGiao', NULL, NULL, '2026-01-11T23:21:08'),
(36, 29, NULL, N'Trương Quốc Thắng', '0392213665', N'357 Pasteur, Phường Thanh Khê, TP. Đà Nẵng', '2026-01-13T15:58:42', 4780000, 0, 0, 'COD', 'DaThanhToan', 'DaGiao', N'Giao buổi tối sau 18h', NULL, '2026-01-14T19:45:42'),
(37, 22, NULL, N'Đỗ Kim Ngân', '0332105341', N'449 Hùng Vương, Phường Bàn Cờ, TP. Hồ Chí Minh', '2026-01-19T14:10:23', 18970000, 0, 0, 'COD', 'DaThanhToan', 'DaGiao', N'Giao buổi tối sau 18h', NULL, '2026-01-21T12:32:23'),
(38, 9, 1, N'Võ Hữu Nhân', '0842437407', N'20/21 Hẻm 173 Cách Mạng Tháng Tám, Phường Bình Thủy, TP. Cần Thơ', '2026-01-20T11:27:22', 1590000, 0, 80000, 'COD', 'DaThanhToan', 'DaGiao', N'Lắp đặt giúp mình nhé', NULL, '2026-01-22T15:06:22'),
(39, 10, NULL, N'Dương Hoàng Cường', '0946403995', N'276 Mậu Thân, Phường Ninh Kiều, TP. Cần Thơ', '2026-01-20T14:59:58', 2490000, 0, 0, 'VNPay', 'DaThanhToan', 'DaGiao', NULL, NULL, '2026-01-23T03:02:58'),
(40, 28, 1, N'Phạm Thu Xuân', '0912234541', N'412 Nguyễn Trãi, Phường Hoàn Kiếm, Hà Nội', '2026-01-21T08:51:08', 1490000, 0, 75000, 'COD', 'DaThanhToan', 'DaGiao', NULL, NULL, '2026-01-23T03:30:08');
INSERT INTO DonHang (MaDonHang, MaTaiKhoan, MaKhuyenMai, TenNguoiNhan, SoDienThoaiNhan, DiaChiGiaoHang, NgayDat, TongTienHang, PhiVanChuyen, TienGiam, PhuongThucThanhToan, TrangThaiThanhToan, TrangThai, GhiChu, LyDoHuy, NgayCapNhat) VALUES
(41, 8, NULL, N'Hoàng Ngọc Thảo', '0960143417', N'43/23 Hẻm 260 Hai Bà Trưng, Phường Nha Trang, Khánh Hòa', '2026-01-21T14:16:54', 27460000, 0, 0, 'COD', 'DaThanhToan', 'DaGiao', NULL, NULL, '2026-01-24T12:40:54'),
(42, 12, NULL, N'Đinh Thu Trang', '0978665167', N'132 Trần Phú, Phường Biên Hòa, Đồng Nai', '2026-01-25T08:36:22', 13990000, 0, 0, 'VNPay', 'DaHoanTien', 'DaHuy', N'Cần xuất hóa đơn VAT', N'Giao hàng không thành công 3 lần', '2026-01-26T10:21:22'),
(43, 13, NULL, N'Dương Bảo Hương', '0828427088', N'Tầng 15, Tòa nhà văn phòng, 103 Quang Trung, Phường Thanh Khê, TP. Đà Nẵng', '2026-01-26T22:07:03', 17980000, 0, 0, 'MoMo', 'DaThanhToan', 'DaGiao', N'Gọi trước khi giao 30 phút', NULL, '2026-01-30T04:14:03'),
(44, 7, NULL, N'Đặng Thu Trang', '0812271781', N'352 Pasteur, Phường Ninh Kiều, TP. Cần Thơ', '2026-01-28T12:44:15', 18990000, 0, 0, 'COD', 'DaThanhToan', 'DaGiao', N'Giao buổi tối sau 18h', NULL, '2026-01-31T17:26:15'),
(45, 18, NULL, N'Huỳnh Tuấn Tiên', '0778007325', N'Tầng 6, Tòa nhà văn phòng, 12 Hùng Vương, Phường Đống Đa, Hà Nội', '2026-01-29T13:16:54', 1490000, 0, 0, 'COD', 'ChuaThanhToan', 'DaHuy', NULL, N'Không còn nhu cầu mua', '2026-01-29T21:09:54'),
(46, 12, NULL, N'Đinh Thu Trang', '0978665167', N'132 Trần Phú, Phường Biên Hòa, Đồng Nai', '2026-01-29T20:17:52', 4290000, 0, 0, 'VNPay', 'DaThanhToan', 'DaGiao', NULL, NULL, '2026-02-02T07:03:52'),
(47, 27, 2, N'Ngô Anh My', '0772695283', N'Tầng 9, Tòa nhà văn phòng, 69 Lê Duẩn, Phường Bắc Nha Trang, Khánh Hòa', '2026-01-30T11:36:45', 11680000, 0, 50000, 'COD', 'DaThanhToan', 'DaGiao', N'Lắp đặt giúp mình nhé', NULL, '2026-02-02T07:45:45'),
(48, 20, NULL, N'Trần Thị Tiên', '0906581266', N'370 Nguyễn Trãi, Phường Sơn Trà, TP. Đà Nẵng', '2026-01-30T13:20:33', 22470000, 0, 0, 'COD', 'DaThanhToan', 'DaGiao', N'Giao cuối tuần', NULL, '2026-02-01T07:50:33'),
(49, 11, NULL, N'Đinh Minh Thịnh', '0813243791', N'Tầng 6, Tòa nhà văn phòng, 15 Võ Văn Kiệt, Phường Cái Khế, TP. Cần Thơ', '2026-01-30T21:36:11', 9990000, 0, 0, 'ChuyenKhoan', 'DaThanhToan', 'DaGiao', NULL, NULL, '2026-02-03T03:27:11'),
(50, 31, NULL, N'Lý Kim Châu', '0916364906', N'311 30 Tháng 4, Phường Đống Đa, Hà Nội', '2026-02-04T21:08:36', 9570000, 0, 0, 'VNPay', 'DaThanhToan', 'DaGiao', NULL, NULL, '2026-02-08T07:26:36'),
(51, 11, 5, N'Đinh Minh Thịnh', '0813243791', N'Tầng 6, Tòa nhà văn phòng, 15 Võ Văn Kiệt, Phường Cái Khế, TP. Cần Thơ', '2026-02-06T15:28:16', 14990000, 0, 500000, 'VNPay', 'DaThanhToan', 'DaGiao', NULL, NULL, '2026-02-09T07:02:16'),
(52, 15, NULL, N'Ngô Thị Hương', '0913341093', N'48/12 Hẻm 161 3 Tháng 2, Phường Bến Thành, TP. Hồ Chí Minh', '2026-02-08T14:28:33', 16980000, 0, 0, 'MoMo', 'DaThanhToan', 'DaGiao', NULL, NULL, '2026-02-09T18:56:33'),
(53, 10, 5, N'Dương Hoàng Cường', '0946403995', N'276 Mậu Thân, Phường Ninh Kiều, TP. Cần Thơ', '2026-02-08T20:28:17', 4680000, 0, 468000, 'ChuyenKhoan', 'DaThanhToan', 'DaGiao', NULL, NULL, '2026-02-12T21:40:17'),
(54, 20, 5, N'Trần Thị Tiên', '0906581266', N'370 Nguyễn Trãi, Phường Sơn Trà, TP. Đà Nẵng', '2026-02-09T13:51:43', 10490000, 0, 500000, 'MoMo', 'DaThanhToan', 'DaGiao', N'Giao buổi tối sau 18h', NULL, '2026-02-12T08:50:43'),
(55, 25, NULL, N'Phan Hữu Đạt', '0798453026', N'32 Hai Bà Trưng, Phường Sơn Trà, TP. Đà Nẵng', '2026-02-09T14:07:08', 19480000, 0, 0, 'ChuyenKhoan', 'DaThanhToan', 'DaGiao', N'Gọi trước khi giao 30 phút', NULL, '2026-02-10T21:45:08'),
(56, 10, NULL, N'Dương Hoàng Cường', '0946403995', N'57/1 Hẻm 101 Hùng Vương, Phường Cái Khế, TP. Cần Thơ', '2026-02-09T20:33:37', 8990000, 0, 0, 'ChuyenKhoan', 'DaThanhToan', 'DaGiao', N'Lắp đặt giúp mình nhé', NULL, '2026-02-13T00:57:37'),
(57, 23, 5, N'Hoàng Minh Thịnh', '0358485484', N'100 Phan Đình Phùng, Phường An Bình, TP. Cần Thơ', '2026-02-11T13:20:46', 12370000, 0, 500000, 'COD', 'DaThanhToan', 'DaGiao', NULL, NULL, '2026-02-14T12:59:46'),
(58, 10, NULL, N'Dương Hoàng Cường', '0946403995', N'276 Mậu Thân, Phường Ninh Kiều, TP. Cần Thơ', '2026-02-12T10:54:10', 17470000, 0, 0, 'COD', 'DaThanhToan', 'DaGiao', N'Lắp đặt giúp mình nhé', NULL, '2026-02-15T04:36:10'),
(59, 25, NULL, N'Phan Hữu Đạt', '0798453026', N'32 Hai Bà Trưng, Phường Sơn Trà, TP. Đà Nẵng', '2026-02-13T14:00:23', 9490000, 0, 0, 'ChuyenKhoan', 'DaHoanTien', 'DaHuy', NULL, N'Đặt nhầm số lượng', '2026-02-13T17:47:23'),
(60, 22, NULL, N'Đỗ Kim Ngân', '0332105341', N'449 Hùng Vương, Phường Bàn Cờ, TP. Hồ Chí Minh', '2026-02-14T14:00:08', 11490000, 0, 0, 'VNPay', 'DaThanhToan', 'DaGiao', NULL, NULL, '2026-02-16T03:45:08'),
(61, 8, 1, N'Hoàng Ngọc Thảo', '0960143417', N'Tầng 7, Tòa nhà văn phòng, 44 Phan Đình Phùng, Phường Nha Trang, Khánh Hòa', '2026-02-15T10:08:54', 9990000, 0, 200000, 'ChuyenKhoan', 'DaHoanTien', 'DaHuy', NULL, N'Khách yêu cầu hủy qua tổng đài', '2026-02-15T23:24:54'),
(62, 17, NULL, N'Vũ Đức Nhân', '0778709841', N'103 Cách Mạng Tháng Tám, Phường An Bình, TP. Cần Thơ', '2026-02-16T12:05:00', 11490000, 0, 0, 'COD', 'DaThanhToan', 'DaGiao', N'Giao giờ hành chính', NULL, '2026-02-20T03:51:00'),
(63, 20, 5, N'Trần Thị Tiên', '0906581266', N'370 Nguyễn Trãi, Phường Sơn Trà, TP. Đà Nẵng', '2026-02-19T11:17:44', 11990000, 0, 500000, 'VNPay', 'DaThanhToan', 'DaGiao', NULL, NULL, '2026-02-21T22:30:44'),
(64, 22, NULL, N'Đỗ Kim Ngân', '0332105341', N'449 Hùng Vương, Phường Bàn Cờ, TP. Hồ Chí Minh', '2026-02-20T22:19:22', 12990000, 0, 0, 'VNPay', 'DaThanhToan', 'DaGiao', NULL, NULL, '2026-02-23T22:41:22'),
(65, 17, NULL, N'Vũ Đức Nhân', '0778709841', N'103 Cách Mạng Tháng Tám, Phường An Bình, TP. Cần Thơ', '2026-03-01T15:08:06', 20480000, 0, 0, 'COD', 'DaThanhToan', 'DaGiao', N'Giao buổi tối sau 18h', NULL, '2026-03-04T13:48:06'),
(66, 32, 3, N'Phan Hoàng Dũng', '0779547578', N'379 Trần Hưng Đạo, Phường Hoàn Kiếm, Hà Nội', '2026-03-07T22:51:49', 12990000, 0, 100000, 'COD', 'DaThanhToan', 'DaGiao', N'Lắp đặt giúp mình nhé', NULL, '2026-03-10T05:38:49'),
(67, 28, NULL, N'Phạm Thu Xuân', '0912234541', N'412 Nguyễn Trãi, Phường Hoàn Kiếm, Hà Nội', '2026-03-10T08:05:04', 9990000, 0, 0, 'COD', 'DaThanhToan', 'DaGiao', NULL, NULL, '2026-03-12T16:12:04'),
(68, 35, NULL, N'Nguyễn Tuấn Đạt', '0963671427', N'178 Võ Văn Kiệt, Phường Long Biên, Hà Nội', '2026-03-11T22:26:51', 6990000, 0, 0, 'COD', 'DaThanhToan', 'DaGiao', NULL, NULL, '2026-03-13T00:54:51'),
(69, 27, NULL, N'Ngô Anh My', '0772695283', N'Tầng 9, Tòa nhà văn phòng, 69 Lê Duẩn, Phường Bắc Nha Trang, Khánh Hòa', '2026-03-13T09:29:03', 2990000, 0, 0, 'VNPay', 'DaHoanTien', 'DaHuy', N'Lắp đặt giúp mình nhé', N'Không còn nhu cầu mua', '2026-03-13T11:26:03'),
(70, 22, NULL, N'Dương Văn Khang', '0987795249', N'Tầng 19, Tòa nhà văn phòng, 172 3 Tháng 2, Phường Bàn Cờ, TP. Hồ Chí Minh', '2026-03-13T20:50:03', 2490000, 0, 0, 'ChuyenKhoan', 'DaThanhToan', 'DaGiao', N'Giao giờ hành chính', NULL, '2026-03-16T10:04:03'),
(71, 36, 3, N'Nguyễn Thành Kiệt', '0840255257', N'282 Nguyễn Văn Cừ, Phường Hải Châu, TP. Đà Nẵng', '2026-03-18T12:51:52', 15580000, 0, 100000, 'MoMo', 'DaThanhToan', 'DaGiao', N'Giao buổi tối sau 18h', NULL, '2026-03-21T23:20:52'),
(72, 22, NULL, N'Đỗ Kim Ngân', '0332105341', N'449 Hùng Vương, Phường Bàn Cờ, TP. Hồ Chí Minh', '2026-03-20T10:16:54', 11370000, 0, 0, 'COD', 'DaThanhToan', 'DaGiao', N'Lắp đặt giúp mình nhé', NULL, '2026-03-24T08:57:54'),
(73, 31, NULL, N'Hồ Thu Chi', '0796044102', N'Tầng 6, Tòa nhà văn phòng, 89 Nguyễn Thị Minh Khai, Phường Cầu Giấy, Hà Nội', '2026-03-21T10:16:57', 5990000, 0, 0, 'ChuyenKhoan', 'DaThanhToan', 'DaGiao', NULL, NULL, '2026-03-22T09:56:57'),
(74, 12, NULL, N'Đinh Thu Trang', '0978665167', N'132 Trần Phú, Phường Biên Hòa, Đồng Nai', '2026-03-30T21:40:38', 17570000, 0, 0, 'COD', 'ChuaThanhToan', 'DaHuy', N'Giao cuối tuần', N'Khách từ chối nhận hàng khi giao', '2026-04-01T09:22:38'),
(75, 17, NULL, N'Vũ Đức Nhân', '0778709841', N'103 Cách Mạng Tháng Tám, Phường An Bình, TP. Cần Thơ', '2026-04-02T19:23:59', 11970000, 0, 0, 'MoMo', 'DaThanhToan', 'DaGiao', NULL, NULL, '2026-04-04T11:34:59'),
(76, 35, NULL, N'Đỗ Văn Anh', '0788336721', N'Tầng 11, Tòa nhà văn phòng, 164 Nguyễn Thị Minh Khai, Phường Cầu Giấy, Hà Nội', '2026-04-04T11:37:40', 22580000, 0, 0, 'ChuyenKhoan', 'DaThanhToan', 'DaGiao', NULL, NULL, '2026-04-07T09:11:40'),
(77, 17, NULL, N'Vũ Đức Nhân', '0778709841', N'103 Cách Mạng Tháng Tám, Phường An Bình, TP. Cần Thơ', '2026-04-08T22:53:26', 8990000, 0, 0, 'MoMo', 'DaThanhToan', 'DaGiao', NULL, NULL, '2026-04-10T10:18:26'),
(78, 41, NULL, N'Đinh Thành Bình', '0827631746', N'Tầng 4, Tòa nhà văn phòng, 21 Lê Lợi, Phường Gò Vấp, TP. Hồ Chí Minh', '2026-04-13T11:00:15', 1690000, 0, 0, 'COD', 'DaThanhToan', 'DaGiao', NULL, NULL, '2026-04-15T18:00:15'),
(79, 35, NULL, N'Đỗ Văn Anh', '0788336721', N'Tầng 11, Tòa nhà văn phòng, 164 Nguyễn Thị Minh Khai, Phường Cầu Giấy, Hà Nội', '2026-04-14T12:20:26', 29070000, 0, 0, 'COD', 'DaThanhToan', 'DaGiao', N'Giao cuối tuần', NULL, '2026-04-16T17:35:26'),
(80, 35, 1, N'Đỗ Văn Anh', '0788336721', N'Tầng 11, Tòa nhà văn phòng, 164 Nguyễn Thị Minh Khai, Phường Cầu Giấy, Hà Nội', '2026-04-18T19:34:10', 13380000, 0, 200000, 'ChuyenKhoan', 'DaThanhToan', 'DaGiao', NULL, NULL, '2026-04-22T09:24:10');
INSERT INTO DonHang (MaDonHang, MaTaiKhoan, MaKhuyenMai, TenNguoiNhan, SoDienThoaiNhan, DiaChiGiaoHang, NgayDat, TongTienHang, PhiVanChuyen, TienGiam, PhuongThucThanhToan, TrangThaiThanhToan, TrangThai, GhiChu, LyDoHuy, NgayCapNhat) VALUES
(81, 17, NULL, N'Vũ Đức Nhân', '0778709841', N'103 Cách Mạng Tháng Tám, Phường An Bình, TP. Cần Thơ', '2026-04-18T20:45:10', 4980000, 0, 0, 'VNPay', 'DaThanhToan', 'DaGiao', NULL, NULL, '2026-04-21T19:42:10'),
(82, 37, NULL, N'Nguyễn Thanh Mai', '0370401866', N'61 Lê Lợi, Phường Long Châu, Vĩnh Long', '2026-04-19T20:22:27', 6480000, 0, 0, 'COD', 'DaThanhToan', 'DaGiao', N'Gọi trước khi giao 30 phút', NULL, '2026-04-21T13:20:27'),
(83, 18, NULL, N'Võ Gia Vinh', '0889897707', N'17/15 Hẻm 173 Nguyễn Thị Minh Khai, Phường Đống Đa, Hà Nội', '2026-04-19T21:57:25', 3290000, 0, 0, 'COD', 'ChuaThanhToan', 'DaHuy', N'Giao cuối tuần', N'Khách hàng không nghe máy sau 3 lần liên hệ xác nhận', '2026-04-20T08:10:25'),
(84, 41, NULL, N'Đinh Thành Bình', '0827631746', N'Tầng 4, Tòa nhà văn phòng, 21 Lê Lợi, Phường Gò Vấp, TP. Hồ Chí Minh', '2026-04-21T21:25:04', 5490000, 0, 0, 'COD', 'DaThanhToan', 'DaGiao', NULL, NULL, '2026-04-23T21:16:04'),
(85, 32, 1, N'Phan Hoàng Dũng', '0779547578', N'379 Trần Hưng Đạo, Phường Hoàn Kiếm, Hà Nội', '2026-04-27T11:26:00', 19380000, 0, 200000, 'MoMo', 'DaThanhToan', 'DaGiao', N'Gọi trước khi giao 30 phút', NULL, '2026-04-30T12:18:00'),
(86, 22, NULL, N'Đỗ Kim Ngân', '0332105341', N'449 Hùng Vương, Phường Bàn Cờ, TP. Hồ Chí Minh', '2026-04-29T12:43:02', 14080000, 0, 0, 'COD', 'DaThanhToan', 'DaGiao', NULL, NULL, '2026-05-02T23:53:02'),
(87, 34, 3, N'Bùi Gia Hân', '0327118168', N'Tầng 13, Tòa nhà văn phòng, 82 Nguyễn Văn Cừ, Phường Long Châu, Vĩnh Long', '2026-04-29T15:44:41', 7470000, 0, 100000, 'COD', 'DaThanhToan', 'DaGiao', NULL, NULL, '2026-05-02T10:00:41'),
(88, 12, 2, N'Đinh Thu Trang', '0978665167', N'132 Trần Phú, Phường Biên Hòa, Đồng Nai', '2026-04-30T13:48:08', 5370000, 0, 50000, 'COD', 'DaThanhToan', 'DaGiao', NULL, NULL, '2026-05-01T12:46:08'),
(89, 43, NULL, N'Bùi Văn Thắng', '0893444229', N'Tầng 13, Tòa nhà văn phòng, 186 Lý Thường Kiệt, Phường Gò Vấp, TP. Hồ Chí Minh', '2026-05-01T14:13:09', 1490000, 0, 0, 'MoMo', 'DaThanhToan', 'DaGiao', N'Gọi trước khi giao 30 phút', NULL, '2026-05-04T20:05:09'),
(90, 7, NULL, N'Đặng Thu Trang', '0812271781', N'352 Pasteur, Phường Ninh Kiều, TP. Cần Thơ', '2026-05-01T15:06:22', 23970000, 0, 0, 'VNPay', 'DaThanhToan', 'DaGiao', N'Lắp đặt giúp mình nhé', NULL, '2026-05-05T16:17:22'),
(91, 15, 6, N'Ngô Thị Hương', '0913341093', N'Tầng 3, Tòa nhà văn phòng, 60 Hai Bà Trưng, Phường Phú Nhuận, TP. Hồ Chí Minh', '2026-05-02T22:52:15', 8990000, 0, 719000, 'COD', 'DaThanhToan', 'DaGiao', N'Giao buổi tối sau 18h', NULL, '2026-05-06T10:26:15'),
(92, 35, 6, N'Đỗ Văn Anh', '0788336721', N'Tầng 11, Tòa nhà văn phòng, 164 Nguyễn Thị Minh Khai, Phường Cầu Giấy, Hà Nội', '2026-05-04T20:19:58', 7970000, 0, 638000, 'COD', 'DaThanhToan', 'DaGiao', NULL, NULL, '2026-05-06T05:40:58'),
(93, 41, NULL, N'Đinh Thành Bình', '0827631746', N'Tầng 4, Tòa nhà văn phòng, 21 Lê Lợi, Phường Gò Vấp, TP. Hồ Chí Minh', '2026-05-05T15:39:53', 1980000, 0, 0, 'ChuyenKhoan', 'DaThanhToan', 'DaGiao', N'Gọi trước khi giao 30 phút', NULL, '2026-05-06T22:37:53'),
(94, 15, NULL, N'Ngô Thị Hương', '0913341093', N'Tầng 3, Tòa nhà văn phòng, 60 Hai Bà Trưng, Phường Phú Nhuận, TP. Hồ Chí Minh', '2026-05-06T13:43:35', 22670000, 0, 0, 'VNPay', 'DaThanhToan', 'DaGiao', N'Lắp đặt giúp mình nhé', NULL, '2026-05-07T20:54:35'),
(95, 37, NULL, N'Nguyễn Thanh Mai', '0370401866', N'59/29 Hẻm 293 Hai Bà Trưng, Phường Long Châu, Vĩnh Long', '2026-05-09T09:07:21', 3490000, 0, 0, 'COD', 'DaThanhToan', 'DaGiao', N'Giao cuối tuần', NULL, '2026-05-11T03:53:21'),
(96, 20, NULL, N'Trần Thị Tiên', '0906581266', N'370 Nguyễn Trãi, Phường Sơn Trà, TP. Đà Nẵng', '2026-05-09T14:16:27', 1490000, 0, 0, 'ChuyenKhoan', 'DaThanhToan', 'DaGiao', N'Gọi trước khi giao 30 phút', NULL, '2026-05-13T13:38:27'),
(97, 37, NULL, N'Nguyễn Thanh Mai', '0370401866', N'59/29 Hẻm 293 Hai Bà Trưng, Phường Long Châu, Vĩnh Long', '2026-05-13T21:58:45', 10470000, 0, 0, 'COD', 'DaThanhToan', 'DaGiao', NULL, NULL, '2026-05-17T08:43:45'),
(98, 41, 6, N'Đinh Thành Bình', '0827631746', N'Tầng 4, Tòa nhà văn phòng, 21 Lê Lợi, Phường Gò Vấp, TP. Hồ Chí Minh', '2026-05-17T13:15:32', 8990000, 0, 719000, 'MoMo', 'DaThanhToan', 'DaGiao', N'Cần xuất hóa đơn VAT', NULL, '2026-05-20T16:43:32'),
(99, 15, NULL, N'Ngô Thị Hương', '0913341093', N'48/12 Hẻm 161 3 Tháng 2, Phường Bến Thành, TP. Hồ Chí Minh', '2026-05-17T21:30:29', 11990000, 0, 0, 'COD', 'DaThanhToan', 'DaGiao', N'Giao buổi tối sau 18h', NULL, '2026-05-19T14:18:29'),
(100, 26, NULL, N'Phạm Bảo Phương', '0938549068', N'355 Lê Duẩn, Phường Hồng Bàng, TP. Hải Phòng', '2026-05-18T20:41:16', 13990000, 0, 0, 'COD', 'DaThanhToan', 'DaGiao', N'Giao cuối tuần', NULL, '2026-05-21T20:53:16'),
(101, 15, NULL, N'Ngô Thị Hương', '0913341093', N'48/12 Hẻm 161 3 Tháng 2, Phường Bến Thành, TP. Hồ Chí Minh', '2026-05-21T12:31:48', 14580000, 0, 0, 'COD', 'DaThanhToan', 'DaGiao', NULL, NULL, '2026-05-23T20:05:48'),
(102, 41, 2, N'Đinh Thành Bình', '0827631746', N'116 Nguyễn Trãi, Phường Gia Định, TP. Hồ Chí Minh', '2026-05-22T20:06:55', 10990000, 0, 50000, 'COD', 'DaThanhToan', 'DaGiao', N'Gọi trước khi giao 30 phút', NULL, '2026-05-24T06:24:55'),
(103, 17, NULL, N'Vũ Đức Nhân', '0778709841', N'103 Cách Mạng Tháng Tám, Phường An Bình, TP. Cần Thơ', '2026-05-23T12:27:18', 10290000, 0, 0, 'COD', 'DaThanhToan', 'DaGiao', NULL, NULL, '2026-05-25T04:45:18'),
(104, 20, NULL, N'Trần Thị Tiên', '0906581266', N'370 Nguyễn Trãi, Phường Sơn Trà, TP. Đà Nẵng', '2026-05-27T11:38:24', 3080000, 0, 0, 'VNPay', 'DaHoanTien', 'DaHuy', NULL, N'Khách yêu cầu hủy qua tổng đài', '2026-05-27T16:06:24'),
(105, 11, NULL, N'Đinh Minh Thịnh', '0813243791', N'391 30 Tháng 4, Phường Sơn Trà, TP. Đà Nẵng', '2026-05-30T12:43:40', 10280000, 0, 0, 'COD', 'DaThanhToan', 'DaGiao', NULL, NULL, '2026-06-02T07:49:40'),
(106, 31, NULL, N'Lý Kim Châu', '0916364906', N'142 Nguyễn Trãi, Phường Thanh Xuân, Hà Nội', '2026-05-31T20:53:11', 16490000, 0, 0, 'COD', 'DaThanhToan', 'DaGiao', N'Lắp đặt giúp mình nhé', NULL, '2026-06-03T06:39:11'),
(107, 35, NULL, N'Nguyễn Tuấn Đạt', '0963671427', N'178 Võ Văn Kiệt, Phường Long Biên, Hà Nội', '2026-06-01T22:39:36', 10840000, 0, 0, 'VNPay', 'DaHoanTien', 'DaHuy', N'Cần xuất hóa đơn VAT', N'Khách hàng không nghe máy sau 3 lần liên hệ xác nhận', '2026-06-03T07:29:36'),
(108, 42, NULL, N'Trương Hồng Châu', '0868913286', N'100 Cách Mạng Tháng Tám, Phường Hai Bà Trưng, Hà Nội', '2026-06-06T15:22:41', 2790000, 0, 0, 'COD', 'DaThanhToan', 'DaGiao', NULL, NULL, '2026-06-09T04:16:41'),
(109, 16, NULL, N'Lâm Gia Lộc', '0845589642', N'Tầng 14, Tòa nhà văn phòng, 102 Nguyễn Huệ, Phường Rạch Giá, An Giang', '2026-06-07T12:31:55', 2790000, 0, 0, 'COD', 'DaThanhToan', 'DaGiao', N'Giao cuối tuần', NULL, '2026-06-08T13:33:55'),
(110, 32, NULL, N'Phan Hoàng Dũng', '0779547578', N'379 Trần Hưng Đạo, Phường Hoàn Kiếm, Hà Nội', '2026-06-07T15:03:33', 10490000, 0, 0, 'VNPay', 'DaThanhToan', 'DaGiao', NULL, NULL, '2026-06-11T13:04:33'),
(111, 38, NULL, N'Hồ Thị Lan', '0792130335', N'17/23 Hẻm 49 Lý Thường Kiệt, Phường Thanh Xuân, Hà Nội', '2026-06-07T19:53:49', 16280000, 0, 0, 'MoMo', 'DaThanhToan', 'DaGiao', N'Cần xuất hóa đơn VAT', NULL, '2026-06-10T19:17:49'),
(112, 13, 1, N'Dương Bảo Hương', '0828427088', N'Tầng 15, Tòa nhà văn phòng, 103 Quang Trung, Phường Thanh Khê, TP. Đà Nẵng', '2026-06-07T20:08:18', 10290000, 0, 200000, 'COD', 'DaThanhToan', 'DaGiao', N'Gọi trước khi giao 30 phút', NULL, '2026-06-09T15:47:18'),
(113, 20, 6, N'Trần Thị Tiên', '0906581266', N'370 Nguyễn Trãi, Phường Sơn Trà, TP. Đà Nẵng', '2026-06-08T08:15:46', 6990000, 0, 559000, 'COD', 'DaThanhToan', 'DaGiao', N'Cần xuất hóa đơn VAT', NULL, '2026-06-09T22:38:46'),
(114, 46, NULL, N'Hoàng Thu Xuân', '0827881107', N'105/24 Hẻm 190 Lý Thường Kiệt, Phường Bắc Nha Trang, Khánh Hòa', '2026-06-08T19:46:44', 5070000, 0, 0, 'ChuyenKhoan', 'DaThanhToan', 'DaGiao', N'Lắp đặt giúp mình nhé', NULL, '2026-06-11T03:14:44'),
(115, 49, NULL, N'Phạm Thu Châu', '0896069201', N'40 Nguyễn Thị Minh Khai, Phường Bình Thủy, TP. Cần Thơ', '2026-06-10T14:40:13', 2690000, 0, 0, 'VNPay', 'DaThanhToan', 'DaGiao', N'Giao cuối tuần', NULL, '2026-06-12T13:13:13'),
(116, 25, 1, N'Phan Hữu Đạt', '0798453026', N'32 Hai Bà Trưng, Phường Sơn Trà, TP. Đà Nẵng', '2026-06-13T13:04:40', 62970000, 0, 200000, 'COD', 'ChuaThanhToan', 'DaHuy', NULL, N'Khách yêu cầu hủy qua tổng đài', '2026-06-13T18:30:40'),
(117, 48, 1, N'Ngô Hữu An', '0833223966', N'5 Võ Văn Kiệt, Phường Hải Châu, TP. Đà Nẵng', '2026-06-14T20:00:38', 1390000, 0, 70000, 'ChuyenKhoan', 'DaHoanTien', 'DaHuy', NULL, N'Giao hàng không thành công 3 lần', '2026-06-15T00:29:38'),
(118, 46, NULL, N'Vũ Thị Thảo', '0815881300', N'87/38 Hẻm 165 Hùng Vương, Phường Tân Định, TP. Hồ Chí Minh', '2026-06-17T13:31:29', 23280000, 0, 0, 'ChuyenKhoan', 'DaThanhToan', 'DaGiao', N'Giao cuối tuần', NULL, '2026-06-21T01:19:29'),
(119, 40, NULL, N'Lê Ngọc Châu', '0827810428', N'66 Cách Mạng Tháng Tám, Phường Long Xuyên, An Giang', '2026-06-20T14:24:47', 7160000, 0, 0, 'COD', 'DaThanhToan', 'DaGiao', N'Giao giờ hành chính', NULL, '2026-06-21T17:39:47'),
(120, 22, NULL, N'Dương Văn Khang', '0987795249', N'Tầng 19, Tòa nhà văn phòng, 172 3 Tháng 2, Phường Bàn Cờ, TP. Hồ Chí Minh', '2026-06-20T22:45:07', 6290000, 0, 0, 'ChuyenKhoan', 'DaThanhToan', 'DaGiao', N'Giao cuối tuần', NULL, '2026-06-23T09:32:07');
INSERT INTO DonHang (MaDonHang, MaTaiKhoan, MaKhuyenMai, TenNguoiNhan, SoDienThoaiNhan, DiaChiGiaoHang, NgayDat, TongTienHang, PhiVanChuyen, TienGiam, PhuongThucThanhToan, TrangThaiThanhToan, TrangThai, GhiChu, LyDoHuy, NgayCapNhat) VALUES
(121, 26, NULL, N'Phạm Bảo Phương', '0938549068', N'355 Lê Duẩn, Phường Hồng Bàng, TP. Hải Phòng', '2026-06-21T13:35:11', 3290000, 0, 0, 'ChuyenKhoan', 'DaThanhToan', 'DaGiao', NULL, NULL, '2026-06-25T08:44:11'),
(122, 37, NULL, N'Nguyễn Thanh Mai', '0370401866', N'59/29 Hẻm 293 Hai Bà Trưng, Phường Long Châu, Vĩnh Long', '2026-06-22T13:55:10', 10290000, 0, 0, 'COD', 'DaThanhToan', 'DaGiao', NULL, NULL, '2026-06-24T06:22:10'),
(123, 22, NULL, N'Đỗ Kim Ngân', '0332105341', N'449 Hùng Vương, Phường Bàn Cờ, TP. Hồ Chí Minh', '2026-06-22T13:59:59', 12570000, 0, 0, 'ChuyenKhoan', 'DaThanhToan', 'DaGiao', N'Giao buổi tối sau 18h', NULL, '2026-06-25T10:35:59'),
(124, 23, NULL, N'Võ Đức Nhi', '0390005581', N'Tầng 6, Tòa nhà văn phòng, 87 Lý Thường Kiệt, Phường Long Biên, Hà Nội', '2026-06-25T13:21:42', 9490000, 0, 0, 'VNPay', 'DaThanhToan', 'DaGiao', NULL, NULL, '2026-06-28T03:18:42'),
(125, 37, NULL, N'Nguyễn Thanh Mai', '0370401866', N'61 Lê Lợi, Phường Long Châu, Vĩnh Long', '2026-06-30T10:23:03', 14990000, 0, 0, 'VNPay', 'DaThanhToan', 'DaGiao', N'Giao giờ hành chính', NULL, '2026-07-04T08:39:03'),
(126, 49, 1, N'Phạm Thu Châu', '0896069201', N'40 Nguyễn Thị Minh Khai, Phường Bình Thủy, TP. Cần Thơ', '2026-07-07T11:56:40', 3590000, 0, 180000, 'VNPay', 'DaThanhToan', 'DaGiao', NULL, NULL, '2026-07-10T20:06:40'),
(127, 42, NULL, N'Trương Hồng Châu', '0868913286', N'100 Cách Mạng Tháng Tám, Phường Hai Bà Trưng, Hà Nội', '2026-07-13T08:13:58', 17280000, 0, 0, 'MoMo', 'DaThanhToan', 'DaGiao', NULL, NULL, '2026-07-16T07:26:58'),
(128, 44, NULL, N'Trần Đức Trí', '0768400816', N'Tầng 10, Tòa nhà văn phòng, 188 Nguyễn Huệ, Phường Long Xuyên, An Giang', '2026-07-15T22:26:23', 3990000, 0, 0, 'COD', 'DaThanhToan', 'DaGiao', NULL, NULL, '2026-07-19T17:23:23'),
(129, 37, NULL, N'Nguyễn Thanh Mai', '0370401866', N'16 Pasteur, Phường Long Châu, Vĩnh Long', '2026-07-16T21:21:16', 11990000, 0, 0, 'COD', 'DaThanhToan', 'DaGiao', NULL, NULL, '2026-07-19T17:00:16'),
(130, 29, NULL, N'Trương Quốc Thắng', '0392213665', N'357 Pasteur, Phường Thanh Khê, TP. Đà Nẵng', '2026-07-17T15:55:23', 3390000, 0, 0, 'COD', 'DaThanhToan', 'DaGiao', NULL, NULL, '2026-07-19T00:56:23'),
(131, 38, NULL, N'Hồ Thị Lan', '0792130335', N'17/23 Hẻm 49 Lý Thường Kiệt, Phường Thanh Xuân, Hà Nội', '2026-07-19T14:46:54', 2690000, 0, 0, 'VNPay', 'DaThanhToan', 'DaGiao', N'Gọi trước khi giao 30 phút', NULL, '2026-07-23T09:28:54'),
(132, 17, 1, N'Vũ Đức Nhân', '0778709841', N'103 Cách Mạng Tháng Tám, Phường An Bình, TP. Cần Thơ', '2026-07-20T10:48:54', 5990000, 0, 200000, 'VNPay', 'DaThanhToan', 'DaGiao', N'Giao cuối tuần', NULL, '2026-07-22T14:05:54'),
(133, 49, NULL, N'Phạm Thu Châu', '0896069201', N'40 Nguyễn Thị Minh Khai, Phường Bình Thủy, TP. Cần Thơ', '2026-07-20T14:47:13', 13990000, 0, 0, 'VNPay', 'DaThanhToan', 'DaGiao', N'Cần xuất hóa đơn VAT', NULL, '2026-07-23T02:30:13'),
(134, 35, 6, N'Đỗ Văn Anh', '0788336721', N'Tầng 11, Tòa nhà văn phòng, 164 Nguyễn Thị Minh Khai, Phường Cầu Giấy, Hà Nội', '2026-07-21T10:54:24', 31670000, 0, 1000000, 'MoMo', 'DaThanhToan', 'DaGiao', N'Giao cuối tuần', NULL, '2026-07-24T14:36:24'),
(135, 41, NULL, N'Đinh Thành Bình', '0827631746', N'116 Nguyễn Trãi, Phường Gia Định, TP. Hồ Chí Minh', '2026-07-22T12:01:00', 4380000, 0, 0, 'COD', 'DaThanhToan', 'DaGiao', NULL, NULL, '2026-07-24T10:16:00'),
(136, 8, NULL, N'Hoàng Ngọc Thảo', '0960143417', N'Tầng 7, Tòa nhà văn phòng, 44 Phan Đình Phùng, Phường Nha Trang, Khánh Hòa', '2026-07-24T15:53:30', 6980000, 0, 0, 'COD', 'DaThanhToan', 'DaGiao', N'Gọi trước khi giao 30 phút', NULL, '2026-07-27T22:49:30'),
(137, 36, 6, N'Nguyễn Thành Kiệt', '0840255257', N'282 Nguyễn Văn Cừ, Phường Hải Châu, TP. Đà Nẵng', '2026-07-24T20:49:47', 15970000, 0, 1000000, 'ChuyenKhoan', 'DaThanhToan', 'DaGiao', NULL, NULL, '2026-07-28T07:12:47'),
(138, 35, NULL, N'Nguyễn Tuấn Đạt', '0963671427', N'178 Võ Văn Kiệt, Phường Long Biên, Hà Nội', '2026-07-25T13:56:16', 790000, 30000, 0, 'COD', 'DaThanhToan', 'DaGiao', NULL, NULL, '2026-07-28T14:25:16'),
(139, 14, 2, N'Nguyễn Thành Dũng', '0362774786', N'100/2 Hẻm 198 Trần Phú, Phường Đống Đa, Hà Nội', '2026-07-26T14:53:50', 990000, 30000, 50000, 'COD', 'DaThanhToan', 'DaGiao', N'Lắp đặt giúp mình nhé', NULL, '2026-07-28T08:27:50'),
(140, 26, NULL, N'Phạm Bảo Phương', '0938549068', N'355 Lê Duẩn, Phường Hồng Bàng, TP. Hải Phòng', '2026-07-31T13:59:20', 4380000, 0, 0, 'COD', 'DaThanhToan', 'DaGiao', N'Lắp đặt giúp mình nhé', NULL, '2026-08-03T19:11:20'),
(141, 46, NULL, N'Vũ Thị Thảo', '0815881300', N'87/38 Hẻm 165 Hùng Vương, Phường Tân Định, TP. Hồ Chí Minh', '2026-08-01T21:30:52', 9670000, 0, 0, 'COD', 'DaThanhToan', 'DaGiao', N'Giao buổi tối sau 18h', NULL, '2026-08-05T09:03:52'),
(142, 51, 6, N'Lê Văn Nhân', '0774320775', N'191 Pasteur, Phường Hoàn Kiếm, Hà Nội', '2026-08-03T09:16:27', 6990000, 0, 559000, 'COD', 'DaThanhToan', 'DaGiao', NULL, NULL, '2026-08-07T00:16:27'),
(143, 41, NULL, N'Đinh Thành Bình', '0827631746', N'Tầng 4, Tòa nhà văn phòng, 21 Lê Lợi, Phường Gò Vấp, TP. Hồ Chí Minh', '2026-08-07T13:57:07', 15980000, 0, 0, 'VNPay', 'DaHoanTien', 'DaHuy', N'Giao giờ hành chính', N'Tôi muốn đổi sang sản phẩm khác', '2026-08-07T16:41:07'),
(144, 18, NULL, N'Huỳnh Tuấn Tiên', '0778007325', N'Tầng 6, Tòa nhà văn phòng, 12 Hùng Vương, Phường Đống Đa, Hà Nội', '2026-08-09T20:05:51', 12970000, 0, 0, 'MoMo', 'DaThanhToan', 'DaGiao', NULL, NULL, '2026-08-11T02:23:51'),
(145, 35, NULL, N'Nguyễn Tuấn Đạt', '0963671427', N'178 Võ Văn Kiệt, Phường Long Biên, Hà Nội', '2026-08-17T10:43:21', 3370000, 0, 0, 'COD', 'DaThanhToan', 'DaGiao', NULL, NULL, '2026-08-19T03:54:21'),
(146, 37, NULL, N'Nguyễn Thanh Mai', '0370401866', N'16 Pasteur, Phường Long Châu, Vĩnh Long', '2026-08-18T10:29:56', 29980000, 0, 0, 'COD', 'DaThanhToan', 'DaGiao', NULL, NULL, '2026-08-20T01:08:56'),
(147, 26, 1, N'Phạm Bảo Phương', '0938549068', N'355 Lê Duẩn, Phường Hồng Bàng, TP. Hải Phòng', '2026-08-18T13:57:16', 2590000, 0, 130000, 'VNPay', 'DaThanhToan', 'DaGiao', N'Giao giờ hành chính', NULL, '2026-08-21T18:23:16'),
(148, 38, NULL, N'Hồ Thị Lan', '0792130335', N'17/23 Hẻm 49 Lý Thường Kiệt, Phường Thanh Xuân, Hà Nội', '2026-08-24T22:44:22', 10990000, 0, 0, 'VNPay', 'DaThanhToan', 'DaGiao', N'Lắp đặt giúp mình nhé', NULL, '2026-08-26T16:17:22'),
(149, 37, 6, N'Nguyễn Thanh Mai', '0370401866', N'16 Pasteur, Phường Long Châu, Vĩnh Long', '2026-08-25T10:33:23', 27370000, 0, 1000000, 'MoMo', 'DaHoanTien', 'DaHuy', N'Giao cuối tuần', N'Khách từ chối nhận hàng khi giao', '2026-08-25T14:21:23'),
(150, 55, NULL, N'Ngô Thành Nam', '0891618226', N'Tầng 19, Tòa nhà văn phòng, 99 Trần Phú, Phường Tây Hồ, Hà Nội', '2026-08-25T11:54:25', 12490000, 0, 0, 'MoMo', 'DaThanhToan', 'DaGiao', N'Giao giờ hành chính', NULL, '2026-08-27T09:46:25'),
(151, 54, NULL, N'Trần Phương Khang', '0767043952', N'Tầng 4, Tòa nhà văn phòng, 57 30 Tháng 4, Phường Tân Phú, TP. Hồ Chí Minh', '2026-08-31T12:16:09', 10380000, 0, 0, 'MoMo', 'DaThanhToan', 'DaGiao', N'Lắp đặt giúp mình nhé', NULL, '2026-09-01T15:59:09'),
(152, 14, 6, N'Nguyễn Thành Dũng', '0362774786', N'100/2 Hẻm 198 Trần Phú, Phường Đống Đa, Hà Nội', '2026-08-31T19:38:53', 14470000, 0, 1000000, 'VNPay', 'DaThanhToan', 'DaGiao', NULL, NULL, '2026-09-02T12:43:53'),
(153, 16, NULL, N'Lâm Gia Lộc', '0845589642', N'Tầng 14, Tòa nhà văn phòng, 102 Nguyễn Huệ, Phường Rạch Giá, An Giang', '2026-09-03T12:02:55', 3590000, 0, 0, 'COD', 'DaThanhToan', 'DaGiao', N'Lắp đặt giúp mình nhé', NULL, '2026-09-05T18:08:55'),
(154, 44, NULL, N'Trần Đức Trí', '0768400816', N'Tầng 10, Tòa nhà văn phòng, 188 Nguyễn Huệ, Phường Long Xuyên, An Giang', '2026-09-05T20:35:17', 18480000, 0, 0, 'MoMo', 'DaThanhToan', 'DaGiao', NULL, NULL, '2026-09-07T05:57:17'),
(155, 38, 1, N'Hồ Thị Lan', '0792130335', N'17/23 Hẻm 49 Lý Thường Kiệt, Phường Thanh Xuân, Hà Nội', '2026-09-07T10:17:06', 3390000, 0, 170000, 'MoMo', 'DaThanhToan', 'DaGiao', N'Giao cuối tuần', NULL, '2026-09-09T05:07:06'),
(156, 13, NULL, N'Dương Bảo Hương', '0828427088', N'Tầng 15, Tòa nhà văn phòng, 103 Quang Trung, Phường Thanh Khê, TP. Đà Nẵng', '2026-09-07T15:59:41', 16280000, 0, 0, 'MoMo', 'DaThanhToan', 'DaGiao', NULL, NULL, '2026-09-09T04:56:41'),
(157, 30, 7, N'Đỗ Hoàng Vinh', '0839606584', N'231 Trần Hưng Đạo, Phường Hai Bà Trưng, Hà Nội', '2026-09-07T19:09:18', 26160000, 0, 300000, 'ChuyenKhoan', 'DaThanhToan', 'DaGiao', N'Gọi trước khi giao 30 phút', NULL, '2026-09-10T01:56:18'),
(158, 55, NULL, N'Ngô Thành Nam', '0891618226', N'Tầng 19, Tòa nhà văn phòng, 99 Trần Phú, Phường Tây Hồ, Hà Nội', '2026-09-08T21:48:58', 8780000, 0, 0, 'COD', 'DaThanhToan', 'DaGiao', N'Gọi trước khi giao 30 phút', NULL, '2026-09-11T09:27:58'),
(159, 41, 7, N'Đinh Thành Bình', '0827631746', N'Tầng 4, Tòa nhà văn phòng, 21 Lê Lợi, Phường Gò Vấp, TP. Hồ Chí Minh', '2026-09-08T22:08:30', 20860000, 0, 300000, 'MoMo', 'DaThanhToan', 'DaGiao', N'Gọi trước khi giao 30 phút', NULL, '2026-09-12T05:24:30'),
(160, 21, NULL, N'Trương Thị Nga', '0988788525', N'34/21 Hẻm 107 Lê Lợi, Phường Bắc Nha Trang, Khánh Hòa', '2026-09-12T11:20:34', 990000, 30000, 0, 'COD', 'DaThanhToan', 'DaGiao', N'Cần xuất hóa đơn VAT', NULL, '2026-09-14T00:18:34');
INSERT INTO DonHang (MaDonHang, MaTaiKhoan, MaKhuyenMai, TenNguoiNhan, SoDienThoaiNhan, DiaChiGiaoHang, NgayDat, TongTienHang, PhiVanChuyen, TienGiam, PhuongThucThanhToan, TrangThaiThanhToan, TrangThai, GhiChu, LyDoHuy, NgayCapNhat) VALUES
(161, 19, NULL, N'Vũ Anh Quân', '0961746671', N'19 Nguyễn Huệ, Phường Sơn Trà, TP. Đà Nẵng', '2026-09-24T09:06:32', 4980000, 0, 0, 'COD', 'DaThanhToan', 'DaGiao', NULL, NULL, '2026-09-26T06:09:32'),
(162, 39, NULL, N'Đinh Quốc Kiệt', '0831196470', N'399 Lê Duẩn, Phường Long Xuyên, An Giang', '2026-09-25T11:14:49', 13180000, 0, 0, 'COD', 'ChuaThanhToan', 'DaHuy', N'Lắp đặt giúp mình nhé', N'Khách yêu cầu hủy qua tổng đài', '2026-09-25T20:03:49'),
(163, 10, NULL, N'Lý Văn Vy', '0356810175', N'Tầng 17, Tòa nhà văn phòng, 192 Nguyễn Trãi, Phường Rạch Giá, An Giang', '2026-09-25T21:31:52', 19960000, 0, 0, 'ChuyenKhoan', 'DaHoanTien', 'DaHuy', NULL, N'Khách từ chối nhận hàng khi giao', '2026-09-26T07:27:52'),
(164, 22, NULL, N'Đỗ Kim Ngân', '0332105341', N'449 Hùng Vương, Phường Bàn Cờ, TP. Hồ Chí Minh', '2026-09-27T21:45:21', 4490000, 0, 0, 'COD', 'DaThanhToan', 'DaGiao', N'Lắp đặt giúp mình nhé', NULL, '2026-10-01T00:48:21'),
(165, 8, NULL, N'Hoàng Ngọc Thảo', '0960143417', N'Tầng 7, Tòa nhà văn phòng, 44 Phan Đình Phùng, Phường Nha Trang, Khánh Hòa', '2026-09-28T22:24:52', 13080000, 0, 0, 'COD', 'ChuaThanhToan', 'DaHuy', NULL, N'Khách yêu cầu hủy qua tổng đài', '2026-09-29T03:25:52'),
(166, 13, NULL, N'Dương Bảo Hương', '0828427088', N'Tầng 15, Tòa nhà văn phòng, 103 Quang Trung, Phường Thanh Khê, TP. Đà Nẵng', '2026-10-03T12:33:59', 3190000, 0, 0, 'VNPay', 'DaHoanTien', 'DaHuy', N'Gọi trước khi giao 30 phút', N'Muốn thay đổi địa chỉ nhận hàng', '2026-10-03T13:20:59'),
(167, 55, NULL, N'Ngô Thành Nam', '0891618226', N'17 Quang Trung, Phường Long Biên, Hà Nội', '2026-10-03T15:11:48', 3790000, 0, 0, 'MoMo', 'DaThanhToan', 'DaGiao', N'Giao buổi tối sau 18h', NULL, '2026-10-05T20:44:48'),
(168, 15, 1, N'Ngô Thị Hương', '0913341093', N'48/12 Hẻm 161 3 Tháng 2, Phường Bến Thành, TP. Hồ Chí Minh', '2026-10-04T08:30:06', 2390000, 0, 120000, 'MoMo', 'DaThanhToan', 'DaGiao', N'Giao cuối tuần', NULL, '2026-10-05T04:54:06'),
(169, 7, NULL, N'Đỗ Tuấn Hiếu', '0346699615', N'82/19 Hẻm 241 Lý Thường Kiệt, Phường Cái Răng, TP. Cần Thơ', '2026-10-08T13:17:58', 5680000, 0, 0, 'COD', 'DaThanhToan', 'DaGiao', N'Gọi trước khi giao 30 phút', NULL, '2026-10-10T07:47:58'),
(170, 26, 8, N'Phạm Bảo Phương', '0938549068', N'355 Lê Duẩn, Phường Hồng Bàng, TP. Hải Phòng', '2026-10-09T09:22:39', 11480000, 0, 300000, 'COD', 'DaThanhToan', 'DaGiao', N'Giao cuối tuần', NULL, '2026-10-12T00:34:39'),
(171, 46, NULL, N'Vũ Thị Thảo', '0815881300', N'87/38 Hẻm 165 Hùng Vương, Phường Tân Định, TP. Hồ Chí Minh', '2026-10-09T12:42:57', 10290000, 0, 0, 'COD', 'ChuaThanhToan', 'DaHuy', NULL, N'Khách yêu cầu hủy qua tổng đài', '2026-10-10T15:32:57'),
(172, 53, NULL, N'Dương Văn Thắng', '0784511405', N'143 Hai Bà Trưng, Phường An Bình, TP. Cần Thơ', '2026-10-09T19:24:54', 1790000, 0, 0, 'COD', 'DaThanhToan', 'DaGiao', NULL, NULL, '2026-10-11T05:12:54'),
(173, 53, NULL, N'Dương Văn Thắng', '0784511405', N'143 Hai Bà Trưng, Phường An Bình, TP. Cần Thơ', '2026-10-10T10:50:23', 20980000, 0, 0, 'MoMo', 'DaThanhToan', 'DaGiao', NULL, NULL, '2026-10-13T20:17:23'),
(174, 41, 8, N'Đinh Thành Bình', '0827631746', N'116 Nguyễn Trãi, Phường Gia Định, TP. Hồ Chí Minh', '2026-10-11T10:56:10', 12990000, 0, 300000, 'MoMo', 'DaHoanTien', 'DaHuy', N'Gọi trước khi giao 30 phút', N'Không còn nhu cầu mua', '2026-10-11T17:34:10'),
(175, 48, NULL, N'Ngô Hữu An', '0833223966', N'91 Nguyễn Huệ, Phường Hải Châu, TP. Đà Nẵng', '2026-10-13T09:52:03', 12490000, 0, 0, 'COD', 'DaThanhToan', 'DaGiao', NULL, NULL, '2026-10-14T20:16:03'),
(176, 40, NULL, N'Lê Ngọc Châu', '0827810428', N'66 Cách Mạng Tháng Tám, Phường Long Xuyên, An Giang', '2026-10-13T20:20:27', 2790000, 0, 0, 'COD', 'DaThanhToan', 'DaGiao', N'Giao buổi tối sau 18h', NULL, '2026-10-15T16:32:27'),
(177, 37, 1, N'Nguyễn Thanh Mai', '0370401866', N'16 Pasteur, Phường Long Châu, Vĩnh Long', '2026-10-14T08:05:22', 11990000, 0, 200000, 'COD', 'DaThanhToan', 'DaGiao', N'Lắp đặt giúp mình nhé', NULL, '2026-10-16T19:48:22'),
(178, 61, NULL, N'Mai Anh Quân', '0945662796', N'17 Nguyễn Văn Cừ, Phường Bến Tre, Vĩnh Long', '2026-10-15T22:36:31', 36480000, 0, 0, 'MoMo', 'DaThanhToan', 'DaGiao', N'Giao cuối tuần', NULL, '2026-10-18T11:31:31'),
(179, 44, NULL, N'Trần Đức Trí', '0768400816', N'197 Trần Hưng Đạo, Phường Bến Thành, TP. Hồ Chí Minh', '2026-10-16T09:36:21', 17270000, 0, 0, 'COD', 'ChuaThanhToan', 'DaHuy', NULL, N'Khách yêu cầu hủy qua tổng đài', '2026-10-16T15:10:21'),
(180, 14, NULL, N'Nguyễn Thành Dũng', '0362774786', N'100/2 Hẻm 198 Trần Phú, Phường Đống Đa, Hà Nội', '2026-10-16T12:11:14', 10780000, 0, 0, 'MoMo', 'DaHoanTien', 'DaHuy', NULL, N'Khách yêu cầu hủy qua tổng đài', '2026-10-17T23:59:14'),
(181, 7, 2, N'Đặng Thu Trang', '0812271781', N'352 Pasteur, Phường Ninh Kiều, TP. Cần Thơ', '2026-10-16T22:25:19', 3590000, 0, 50000, 'MoMo', 'DaThanhToan', 'DaGiao', N'Giao buổi tối sau 18h', NULL, '2026-10-18T21:02:19'),
(182, 35, NULL, N'Nguyễn Tuấn Đạt', '0963671427', N'178 Võ Văn Kiệt, Phường Long Biên, Hà Nội', '2026-10-17T19:03:16', 17080000, 0, 0, 'ChuyenKhoan', 'DaThanhToan', 'ChoXacNhan', N'Gọi trước khi giao 30 phút', NULL, NULL),
(183, 11, NULL, N'Đinh Minh Thịnh', '0813243791', N'Tầng 6, Tòa nhà văn phòng, 15 Võ Văn Kiệt, Phường Cái Khế, TP. Cần Thơ', '2026-10-17T19:47:09', 16480000, 0, 0, 'VNPay', 'DaThanhToan', 'DaXacNhan', N'Lắp đặt giúp mình nhé', NULL, '2026-10-18T13:12:51'),
(184, 25, NULL, N'Phan Hữu Đạt', '0798453026', N'32 Hai Bà Trưng, Phường Sơn Trà, TP. Đà Nẵng', '2026-10-18T11:30:29', 31480000, 0, 0, 'COD', 'ChuaThanhToan', 'DangGiao', NULL, NULL, '2026-10-19T17:12:13'),
(185, 23, NULL, N'Ngô Tuấn Lan', '0322728792', N'96 30 Tháng 4, Phường Đống Đa, Hà Nội', '2026-10-18T11:50:49', 24960000, 0, 0, 'MoMo', 'DaThanhToan', 'ChoXacNhan', N'Giao cuối tuần', NULL, NULL),
(186, 46, 1, N'Vũ Thị Thảo', '0815881300', N'87/38 Hẻm 165 Hùng Vương, Phường Tân Định, TP. Hồ Chí Minh', '2026-10-18T16:06:10', 26470000, 0, 200000, 'COD', 'ChuaThanhToan', 'DaXacNhan', N'Gọi trước khi giao 30 phút', NULL, '2026-10-19T04:27:07'),
(187, 59, NULL, N'Lê Gia Khang', '0781797496', N'42/20 Hẻm 232 Hùng Vương, Phường Sài Gòn, TP. Hồ Chí Minh', '2026-10-18T21:56:18', 10990000, 0, 0, 'COD', 'ChuaThanhToan', 'DangGiao', NULL, NULL, '2026-10-19T21:53:50'),
(188, 64, NULL, N'Phạm Đức Quân', '0396144380', N'428 Lê Lợi, Phường Gò Vấp, TP. Hồ Chí Minh', '2026-10-19T08:47:33', 5990000, 0, 0, 'ChuyenKhoan', 'DaThanhToan', 'DaGiao', N'Giao buổi tối sau 18h', NULL, '2026-10-20T12:35:37'),
(189, 31, 1, N'Lý Kim Châu', '0916364906', N'311 30 Tháng 4, Phường Đống Đa, Hà Nội', '2026-10-19T12:43:52', 10490000, 0, 200000, 'ChuyenKhoan', 'DaThanhToan', 'ChoXacNhan', N'Gọi trước khi giao 30 phút', NULL, NULL),
(190, 41, 1, N'Đinh Thành Bình', '0827631746', N'Tầng 4, Tòa nhà văn phòng, 21 Lê Lợi, Phường Gò Vấp, TP. Hồ Chí Minh', '2026-10-19T12:53:10', 31960000, 0, 200000, 'VNPay', 'DaThanhToan', 'DangGiao', NULL, NULL, '2026-10-20T04:37:25'),
(191, 17, NULL, N'Vũ Đức Nhân', '0778709841', N'103 Cách Mạng Tháng Tám, Phường An Bình, TP. Cần Thơ', '2026-10-19T15:55:22', 2690000, 0, 0, 'MoMo', 'DaThanhToan', 'DaXacNhan', N'Giao giờ hành chính', NULL, '2026-10-19T22:19:01'),
(192, 53, NULL, N'Dương Văn Thắng', '0784511405', N'143 Hai Bà Trưng, Phường An Bình, TP. Cần Thơ', '2026-10-19T16:03:33', 6180000, 0, 0, 'MoMo', 'DaHoanTien', 'DaHuy', NULL, N'Muốn thay đổi địa chỉ nhận hàng', '2026-10-19T23:41:29'),
(193, 33, 1, N'Vũ Bảo Nhi', '0821218687', N'55/37 Hẻm 27 Nguyễn Văn Cừ, Phường Biên Hòa, Đồng Nai', '2026-10-19T16:12:39', 9870000, 0, 200000, 'ChuyenKhoan', 'DaThanhToan', 'ChoXacNhan', N'Giao giờ hành chính', NULL, NULL),
(194, 25, 1, N'Phan Hữu Đạt', '0798453026', N'32 Hai Bà Trưng, Phường Sơn Trà, TP. Đà Nẵng', '2026-10-19T17:32:37', 15260000, 0, 200000, 'MoMo', 'DaThanhToan', 'DaXacNhan', N'Giao cuối tuần', NULL, '2026-10-19T23:31:57'),
(195, 20, NULL, N'Trần Thị Tiên', '0906581266', N'370 Nguyễn Trãi, Phường Sơn Trà, TP. Đà Nẵng', '2026-10-19T20:03:01', 17980000, 0, 0, 'COD', 'ChuaThanhToan', 'DangGiao', NULL, NULL, '2026-10-20T07:50:51'),
(196, 7, 2, N'Đặng Thu Trang', '0812271781', N'352 Pasteur, Phường Ninh Kiều, TP. Cần Thơ', '2026-10-20T11:57:49', 990000, 30000, 50000, 'COD', 'ChuaThanhToan', 'ChoXacNhan', N'Giao cuối tuần', NULL, NULL),
(197, 7, NULL, N'Đặng Thu Trang', '0812271781', N'352 Pasteur, Phường Ninh Kiều, TP. Cần Thơ', '2026-10-20T12:56:33', 7280000, 0, 0, 'MoMo', 'DaThanhToan', 'DaXacNhan', NULL, NULL, '2026-10-20T14:04:54');
SET IDENTITY_INSERT DonHang OFF;
GO

/* ---- 5.13 ChiTietDonHang: Chi tiết đơn hàng - 298 dòng ---- */
INSERT INTO ChiTietDonHang (MaDonHang, MaSanPham, SoLuong, DonGia) VALUES
(1, 16, 2, 10990000),
(2, 57, 1, 3990000),
(3, 9, 1, 8990000),
(3, 60, 3, 2390000),
(4, 18, 1, 8490000),
(5, 68, 2, 4490000),
(6, 9, 1, 8990000),
(7, 3, 1, 12990000),
(8, 32, 1, 1290000),
(8, 67, 1, 12490000),
(8, 73, 1, 4490000),
(9, 77, 1, 590000),
(10, 20, 1, 6290000),
(11, 7, 1, 9990000),
(12, 4, 1, 5490000),
(13, 8, 1, 9990000),
(13, 66, 1, 4990000),
(14, 28, 1, 2390000),
(15, 13, 1, 16490000),
(15, 66, 1, 5990000),
(16, 49, 1, 990000),
(16, 66, 1, 4990000),
(17, 40, 1, 2890000),
(18, 22, 1, 10490000),
(18, 57, 1, 3990000),
(19, 47, 1, 1390000),
(20, 57, 1, 3990000),
(21, 9, 1, 8990000),
(22, 23, 1, 16990000),
(22, 67, 1, 12490000),
(23, 20, 1, 5690000),
(23, 44, 1, 1590000),
(24, 19, 1, 8990000),
(25, 14, 1, 9690000),
(25, 19, 1, 8990000),
(26, 27, 1, 32990000),
(27, 46, 1, 4990000),
(27, 69, 2, 2590000),
(28, 51, 1, 8490000),
(29, 6, 1, 18990000);
INSERT INTO ChiTietDonHang (MaDonHang, MaSanPham, SoLuong, DonGia) VALUES
(29, 49, 1, 1190000),
(30, 48, 1, 11990000),
(31, 71, 1, 3590000),
(32, 77, 2, 590000),
(33, 66, 2, 4990000),
(34, 26, 1, 5290000),
(34, 52, 1, 7290000),
(35, 9, 1, 10990000),
(35, 39, 2, 2290000),
(35, 49, 1, 1190000),
(36, 60, 2, 2390000),
(37, 3, 1, 12990000),
(37, 42, 2, 2990000),
(38, 33, 1, 1590000),
(39, 38, 1, 2490000),
(40, 64, 1, 1490000),
(41, 9, 1, 10990000),
(41, 54, 1, 9490000),
(41, 63, 2, 3490000),
(42, 48, 1, 13990000),
(43, 4, 1, 5490000),
(43, 67, 1, 12490000),
(44, 6, 1, 18990000),
(45, 64, 1, 1490000),
(46, 30, 1, 4290000),
(47, 11, 1, 8290000),
(47, 74, 1, 3390000),
(48, 66, 2, 4990000),
(48, 67, 1, 12490000),
(49, 7, 1, 9990000),
(50, 28, 1, 2390000),
(50, 71, 2, 3590000),
(51, 15, 1, 14990000),
(52, 1, 1, 6990000),
(52, 16, 1, 9990000),
(53, 28, 1, 2390000),
(53, 39, 1, 2290000),
(54, 2, 1, 10490000),
(55, 16, 1, 10990000),
(55, 18, 1, 8490000);
INSERT INTO ChiTietDonHang (MaDonHang, MaSanPham, SoLuong, DonGia) VALUES
(56, 19, 1, 8990000),
(57, 68, 2, 4490000),
(57, 74, 1, 3390000),
(58, 15, 1, 14990000),
(58, 31, 1, 590000),
(58, 35, 1, 1890000),
(59, 18, 1, 9490000),
(60, 3, 1, 11490000),
(61, 7, 1, 9990000),
(62, 3, 1, 11490000),
(63, 8, 1, 11990000),
(64, 3, 1, 12990000),
(65, 9, 1, 10990000),
(65, 18, 1, 9490000),
(66, 21, 1, 12990000),
(67, 8, 1, 9990000),
(68, 1, 1, 6990000),
(69, 42, 1, 2990000),
(70, 38, 1, 2490000),
(71, 15, 1, 14990000),
(71, 31, 1, 590000),
(72, 68, 3, 3790000),
(73, 66, 1, 5990000),
(74, 18, 1, 9490000),
(74, 26, 1, 5290000),
(74, 75, 1, 2790000),
(75, 11, 1, 8290000),
(75, 28, 1, 2690000),
(75, 65, 1, 990000),
(76, 13, 1, 18990000),
(76, 71, 1, 3590000),
(77, 19, 1, 8990000),
(78, 61, 1, 1690000),
(79, 17, 2, 10290000),
(79, 18, 1, 8490000),
(80, 45, 1, 890000),
(80, 67, 1, 12490000),
(81, 38, 2, 2490000),
(82, 64, 1, 1490000),
(82, 66, 1, 4990000);
INSERT INTO ChiTietDonHang (MaDonHang, MaSanPham, SoLuong, DonGia) VALUES
(83, 40, 1, 3290000),
(84, 4, 1, 5490000),
(85, 14, 2, 9690000),
(86, 14, 1, 10490000),
(86, 71, 1, 3590000),
(87, 20, 1, 6290000),
(87, 31, 2, 590000),
(88, 32, 2, 1290000),
(88, 56, 1, 2790000),
(89, 64, 1, 1490000),
(90, 16, 1, 9990000),
(90, 19, 1, 8990000),
(90, 66, 1, 4990000),
(91, 9, 1, 8990000),
(92, 56, 2, 3490000),
(92, 65, 1, 990000),
(93, 65, 2, 990000),
(94, 14, 2, 9690000),
(94, 55, 1, 3290000),
(95, 63, 1, 3490000),
(96, 64, 1, 1490000),
(97, 26, 1, 5290000),
(97, 69, 2, 2590000),
(98, 19, 1, 8990000),
(99, 48, 1, 11990000),
(100, 48, 1, 13990000),
(101, 8, 1, 11990000),
(101, 69, 1, 2590000),
(102, 9, 1, 10990000),
(103, 17, 1, 10290000),
(104, 31, 1, 690000),
(104, 60, 1, 2390000),
(105, 19, 1, 8990000),
(105, 32, 1, 1290000),
(106, 13, 1, 16490000),
(107, 33, 2, 1590000),
(107, 68, 1, 3790000),
(107, 79, 3, 1290000),
(108, 72, 1, 2790000),
(109, 56, 1, 2790000);
INSERT INTO ChiTietDonHang (MaDonHang, MaSanPham, SoLuong, DonGia) VALUES
(110, 14, 1, 10490000),
(111, 17, 1, 10290000),
(111, 66, 1, 5990000),
(112, 17, 1, 10290000),
(113, 59, 1, 6990000),
(114, 61, 3, 1690000),
(115, 62, 1, 2690000),
(116, 15, 2, 14990000),
(116, 27, 1, 32990000),
(117, 47, 1, 1390000),
(118, 11, 1, 8290000),
(118, 15, 1, 14990000),
(119, 28, 1, 2690000),
(119, 64, 3, 1490000),
(120, 20, 1, 6290000),
(121, 62, 1, 3290000),
(122, 17, 1, 10290000),
(123, 22, 1, 8990000),
(123, 33, 1, 1590000),
(123, 43, 1, 1990000),
(124, 18, 1, 9490000),
(125, 67, 1, 14990000),
(126, 71, 1, 3590000),
(127, 26, 1, 5290000),
(127, 48, 1, 11990000),
(128, 57, 1, 3990000),
(129, 48, 1, 11990000),
(130, 74, 1, 3390000),
(131, 62, 1, 2690000),
(132, 66, 1, 5990000),
(133, 48, 1, 13990000),
(134, 6, 1, 21990000),
(134, 52, 1, 7290000),
(134, 60, 1, 2390000),
(135, 38, 2, 2190000),
(136, 43, 1, 1990000),
(136, 58, 1, 4990000),
(137, 9, 1, 8990000),
(137, 20, 1, 5690000),
(137, 32, 1, 1290000);
INSERT INTO ChiTietDonHang (MaDonHang, MaSanPham, SoLuong, DonGia) VALUES
(138, 45, 1, 790000),
(139, 49, 1, 990000),
(140, 43, 2, 2190000),
(141, 40, 1, 2890000),
(141, 56, 1, 2790000),
(141, 57, 1, 3990000),
(142, 1, 1, 6990000),
(143, 8, 1, 9990000),
(143, 66, 1, 5990000),
(144, 65, 1, 990000),
(144, 66, 2, 5990000),
(145, 31, 2, 590000),
(145, 43, 1, 2190000),
(146, 13, 1, 18990000),
(146, 21, 1, 10990000),
(147, 69, 1, 2590000),
(148, 9, 1, 10990000),
(149, 15, 1, 14990000),
(149, 40, 1, 2890000),
(149, 54, 1, 9490000),
(150, 67, 1, 12490000),
(151, 19, 1, 8990000),
(151, 47, 1, 1390000),
(152, 49, 2, 990000),
(152, 67, 1, 12490000),
(153, 71, 1, 3590000),
(154, 48, 1, 13990000),
(154, 68, 1, 4490000),
(155, 74, 1, 3390000),
(156, 23, 1, 14990000),
(156, 32, 1, 1290000),
(157, 14, 2, 10490000),
(157, 69, 2, 2590000),
(158, 10, 1, 5890000),
(158, 40, 1, 2890000),
(159, 39, 3, 2290000),
(159, 48, 1, 13990000),
(160, 49, 1, 990000),
(161, 34, 2, 2490000),
(162, 8, 1, 11990000);
INSERT INTO ChiTietDonHang (MaDonHang, MaSanPham, SoLuong, DonGia) VALUES
(162, 29, 1, 1190000),
(163, 58, 1, 4990000),
(163, 66, 3, 4990000),
(164, 73, 1, 4490000),
(165, 3, 1, 11490000),
(165, 33, 1, 1590000),
(166, 70, 1, 3190000),
(167, 68, 1, 3790000),
(168, 60, 1, 2390000),
(169, 39, 1, 2290000),
(169, 74, 1, 3390000),
(170, 8, 1, 9990000),
(170, 64, 1, 1490000),
(171, 17, 1, 10290000),
(172, 37, 1, 1790000),
(173, 14, 2, 10490000),
(174, 21, 1, 12990000),
(175, 67, 1, 12490000),
(176, 72, 1, 2790000),
(177, 48, 1, 11990000),
(178, 24, 1, 34990000),
(178, 64, 1, 1490000),
(179, 51, 1, 8490000),
(179, 66, 1, 5990000),
(179, 75, 1, 2790000),
(180, 18, 1, 8490000),
(180, 39, 1, 2290000),
(181, 71, 1, 3590000),
(182, 13, 1, 16490000),
(182, 31, 1, 590000),
(183, 18, 1, 9490000),
(183, 59, 1, 6990000),
(184, 13, 1, 18990000),
(184, 67, 1, 12490000),
(185, 8, 1, 11990000),
(185, 57, 2, 3990000),
(185, 66, 1, 4990000),
(186, 2, 1, 9390000),
(186, 13, 1, 16490000),
(186, 31, 1, 590000);
INSERT INTO ChiTietDonHang (MaDonHang, MaSanPham, SoLuong, DonGia) VALUES
(187, 21, 1, 10990000),
(188, 66, 1, 5990000),
(189, 2, 1, 10490000),
(190, 3, 1, 12990000),
(190, 23, 1, 14990000),
(190, 43, 2, 1990000),
(191, 28, 1, 2690000),
(192, 29, 1, 1190000),
(192, 66, 1, 4990000),
(193, 62, 3, 3290000),
(194, 3, 1, 11490000),
(194, 43, 1, 2190000),
(194, 45, 2, 790000),
(195, 9, 1, 8990000),
(195, 19, 1, 8990000),
(196, 49, 1, 990000),
(197, 39, 1, 2290000),
(197, 66, 1, 4990000);
GO

/* ---- 5.14 LichSuDonHang: Lịch sử trạng thái đơn hàng - 729 dòng ---- */
SET IDENTITY_INSERT LichSuDonHang ON;
INSERT INTO LichSuDonHang (MaLichSu, MaDonHang, TrangThaiCu, TrangThaiMoi, MaTaiKhoan, GhiChu, ThoiGian) VALUES
(1, 1, NULL, 'ChoXacNhan', 12, N'Khách hàng đặt hàng', '2025-11-03T20:01:30'),
(2, 1, 'ChoXacNhan', 'DaXacNhan', 4, N'Đã gọi điện xác nhận với khách', '2025-11-04T00:02:30'),
(3, 1, 'DaXacNhan', 'DangGiao', 3, N'Đã bàn giao cho đơn vị vận chuyển', '2025-11-05T05:02:30'),
(4, 1, 'DangGiao', 'DaGiao', 3, N'Giao hàng thành công', '2025-11-06T03:02:30'),
(5, 2, NULL, 'ChoXacNhan', 14, N'Khách hàng đặt hàng', '2025-11-04T09:28:26'),
(6, 2, 'ChoXacNhan', 'DaXacNhan', 4, N'Đã gọi điện xác nhận với khách', '2025-11-04T10:08:26'),
(7, 2, 'DaXacNhan', 'DangGiao', 3, N'Đã bàn giao cho đơn vị vận chuyển', '2025-11-04T23:08:26'),
(8, 2, 'DangGiao', 'DaGiao', 3, N'Giao hàng thành công', '2025-11-07T13:08:26'),
(9, 3, NULL, 'ChoXacNhan', 8, N'Khách hàng đặt hàng', '2025-11-06T08:25:13'),
(10, 3, 'ChoXacNhan', 'DaXacNhan', 5, N'Đã gọi điện xác nhận với khách', '2025-11-06T12:29:13'),
(11, 3, 'DaXacNhan', 'DangGiao', 6, N'Đã bàn giao cho đơn vị vận chuyển', '2025-11-06T16:29:13'),
(12, 3, 'DangGiao', 'DaGiao', 6, N'Giao hàng thành công', '2025-11-08T04:29:13'),
(13, 4, NULL, 'ChoXacNhan', 7, N'Khách hàng đặt hàng', '2025-11-06T21:50:24'),
(14, 4, 'ChoXacNhan', 'DaXacNhan', 5, N'Đã gọi điện xác nhận với khách', '2025-11-06T23:51:24'),
(15, 4, 'DaXacNhan', 'DangGiao', 3, N'Đã bàn giao cho đơn vị vận chuyển', '2025-11-08T04:51:24'),
(16, 4, 'DangGiao', 'DaGiao', 3, N'Giao hàng thành công', '2025-11-08T21:51:24'),
(17, 5, NULL, 'ChoXacNhan', 15, N'Khách hàng đặt hàng', '2025-11-08T09:06:44'),
(18, 5, 'ChoXacNhan', 'DaXacNhan', 6, N'Đã gọi điện xác nhận với khách', '2025-11-08T11:40:44'),
(19, 5, 'DaXacNhan', 'DangGiao', 3, N'Đã bàn giao cho đơn vị vận chuyển', '2025-11-08T19:40:44'),
(20, 5, 'DangGiao', 'DaGiao', 3, N'Giao hàng thành công', '2025-11-09T05:40:44'),
(21, 6, NULL, 'ChoXacNhan', 12, N'Khách hàng đặt hàng', '2025-11-09T11:55:44'),
(22, 6, 'ChoXacNhan', 'DaXacNhan', 4, N'Đã gọi điện xác nhận với khách', '2025-11-09T13:48:44'),
(23, 6, 'DaXacNhan', 'DangGiao', 3, N'Đã bàn giao cho đơn vị vận chuyển', '2025-11-10T04:48:44'),
(24, 6, 'DangGiao', 'DaGiao', 3, N'Giao hàng thành công', '2025-11-12T13:48:44'),
(25, 7, NULL, 'ChoXacNhan', 17, N'Khách hàng đặt hàng', '2025-11-10T11:35:19'),
(26, 7, 'ChoXacNhan', 'DaXacNhan', 6, N'Đã gọi điện xác nhận với khách', '2025-11-10T15:10:19'),
(27, 7, 'DaXacNhan', 'DangGiao', 3, N'Đã bàn giao cho đơn vị vận chuyển', '2025-11-10T22:10:19'),
(28, 7, 'DangGiao', 'DaGiao', 3, N'Giao hàng thành công', '2025-11-13T04:10:19'),
(29, 8, NULL, 'ChoXacNhan', 20, N'Khách hàng đặt hàng', '2025-11-13T19:42:21'),
(30, 8, 'ChoXacNhan', 'DaXacNhan', 5, N'Đã gọi điện xác nhận với khách', '2025-11-13T23:08:21'),
(31, 8, 'DaXacNhan', 'DangGiao', 4, N'Đã bàn giao cho đơn vị vận chuyển', '2025-11-14T19:08:21'),
(32, 8, 'DangGiao', 'DaGiao', 4, N'Giao hàng thành công', '2025-11-17T09:08:21'),
(33, 9, NULL, 'ChoXacNhan', 20, N'Khách hàng đặt hàng', '2025-11-16T21:05:10'),
(34, 9, 'ChoXacNhan', 'DaXacNhan', 3, N'Đã gọi điện xác nhận với khách', '2025-11-16T23:00:10'),
(35, 9, 'DaXacNhan', 'DangGiao', 3, N'Đã bàn giao cho đơn vị vận chuyển', '2025-11-17T20:00:10'),
(36, 9, 'DangGiao', 'DaGiao', 3, N'Giao hàng thành công', '2025-11-18T06:00:10'),
(37, 10, NULL, 'ChoXacNhan', 17, N'Khách hàng đặt hàng', '2025-11-16T21:28:02'),
(38, 10, 'ChoXacNhan', 'DaHuy', 6, N'Khách từ chối nhận hàng khi giao', '2025-11-17T05:43:02'),
(39, 11, NULL, 'ChoXacNhan', 8, N'Khách hàng đặt hàng', '2025-11-22T08:08:17'),
(40, 11, 'ChoXacNhan', 'DaXacNhan', 5, N'Đã gọi điện xác nhận với khách', '2025-11-22T09:40:17');
INSERT INTO LichSuDonHang (MaLichSu, MaDonHang, TrangThaiCu, TrangThaiMoi, MaTaiKhoan, GhiChu, ThoiGian) VALUES
(41, 11, 'DaXacNhan', 'DangGiao', 6, N'Đã bàn giao cho đơn vị vận chuyển', '2025-11-22T21:40:17'),
(42, 11, 'DangGiao', 'DaGiao', 6, N'Giao hàng thành công', '2025-11-24T08:40:17'),
(43, 12, NULL, 'ChoXacNhan', 7, N'Khách hàng đặt hàng', '2025-11-23T08:35:12'),
(44, 12, 'ChoXacNhan', 'DaXacNhan', 6, N'Đã gọi điện xác nhận với khách', '2025-11-23T11:48:12'),
(45, 12, 'DaXacNhan', 'DangGiao', 5, N'Đã bàn giao cho đơn vị vận chuyển', '2025-11-23T15:48:12'),
(46, 12, 'DangGiao', 'DaGiao', 5, N'Giao hàng thành công', '2025-11-25T14:48:12'),
(47, 13, NULL, 'ChoXacNhan', 22, N'Khách hàng đặt hàng', '2025-11-23T15:16:41'),
(48, 13, 'ChoXacNhan', 'DaXacNhan', 5, N'Đã gọi điện xác nhận với khách', '2025-11-23T16:21:41'),
(49, 13, 'DaXacNhan', 'DangGiao', 5, N'Đã bàn giao cho đơn vị vận chuyển', '2025-11-24T04:21:41'),
(50, 13, 'DangGiao', 'DaGiao', 5, N'Giao hàng thành công', '2025-11-25T10:21:41'),
(51, 14, NULL, 'ChoXacNhan', 7, N'Khách hàng đặt hàng', '2025-11-24T15:45:10'),
(52, 14, 'ChoXacNhan', 'DaXacNhan', 6, N'Đã gọi điện xác nhận với khách', '2025-11-24T19:10:10'),
(53, 14, 'DaXacNhan', 'DangGiao', 6, N'Đã bàn giao cho đơn vị vận chuyển', '2025-11-24T23:10:10'),
(54, 14, 'DangGiao', 'DaGiao', 6, N'Giao hàng thành công', '2025-11-26T21:10:10'),
(55, 15, NULL, 'ChoXacNhan', 22, N'Khách hàng đặt hàng', '2025-11-27T09:18:23'),
(56, 15, 'ChoXacNhan', 'DaHuy', 5, N'Khách hàng không nghe máy sau 3 lần liên hệ xác nhận', '2025-11-27T14:15:23'),
(57, 16, NULL, 'ChoXacNhan', 15, N'Khách hàng đặt hàng', '2025-11-27T15:03:23'),
(58, 16, 'ChoXacNhan', 'DaXacNhan', 5, N'Đã gọi điện xác nhận với khách', '2025-11-27T15:56:23'),
(59, 16, 'DaXacNhan', 'DangGiao', 4, N'Đã bàn giao cho đơn vị vận chuyển', '2025-11-28T01:56:23'),
(60, 16, 'DangGiao', 'DaGiao', 4, N'Giao hàng thành công', '2025-11-30T10:56:23'),
(61, 17, NULL, 'ChoXacNhan', 18, N'Khách hàng đặt hàng', '2025-12-06T13:29:14'),
(62, 17, 'ChoXacNhan', 'DaXacNhan', 5, N'Đã gọi điện xác nhận với khách', '2025-12-06T14:05:14'),
(63, 17, 'DaXacNhan', 'DangGiao', 5, N'Đã bàn giao cho đơn vị vận chuyển', '2025-12-07T10:05:14'),
(64, 17, 'DangGiao', 'DaGiao', 5, N'Giao hàng thành công', '2025-12-08T08:05:14'),
(65, 18, NULL, 'ChoXacNhan', 15, N'Khách hàng đặt hàng', '2025-12-07T14:12:49'),
(66, 18, 'ChoXacNhan', 'DaXacNhan', 5, N'Đã gọi điện xác nhận với khách', '2025-12-07T14:43:49'),
(67, 18, 'DaXacNhan', 'DangGiao', 5, N'Đã bàn giao cho đơn vị vận chuyển', '2025-12-08T15:43:49'),
(68, 18, 'DangGiao', 'DaGiao', 5, N'Giao hàng thành công', '2025-12-10T15:43:49'),
(69, 19, NULL, 'ChoXacNhan', 15, N'Khách hàng đặt hàng', '2025-12-14T19:34:48'),
(70, 19, 'ChoXacNhan', 'DaXacNhan', 6, N'Đã gọi điện xác nhận với khách', '2025-12-14T23:51:48'),
(71, 19, 'DaXacNhan', 'DangGiao', 3, N'Đã bàn giao cho đơn vị vận chuyển', '2025-12-15T13:51:48'),
(72, 19, 'DangGiao', 'DaGiao', 3, N'Giao hàng thành công', '2025-12-17T22:51:48'),
(73, 20, NULL, 'ChoXacNhan', 15, N'Khách hàng đặt hàng', '2025-12-15T11:47:30'),
(74, 20, 'ChoXacNhan', 'DaXacNhan', 5, N'Đã gọi điện xác nhận với khách', '2025-12-15T13:33:30'),
(75, 20, 'DaXacNhan', 'DangGiao', 6, N'Đã bàn giao cho đơn vị vận chuyển', '2025-12-15T17:33:30'),
(76, 20, 'DangGiao', 'DaGiao', 6, N'Giao hàng thành công', '2025-12-18T11:33:30'),
(77, 21, NULL, 'ChoXacNhan', 26, N'Khách hàng đặt hàng', '2025-12-17T20:37:53'),
(78, 21, 'ChoXacNhan', 'DaXacNhan', 4, N'Đã gọi điện xác nhận với khách', '2025-12-17T22:52:53'),
(79, 21, 'DaXacNhan', 'DangGiao', 4, N'Đã bàn giao cho đơn vị vận chuyển', '2025-12-18T05:52:53'),
(80, 21, 'DangGiao', 'DaGiao', 4, N'Giao hàng thành công', '2025-12-19T14:52:53');
INSERT INTO LichSuDonHang (MaLichSu, MaDonHang, TrangThaiCu, TrangThaiMoi, MaTaiKhoan, GhiChu, ThoiGian) VALUES
(81, 22, NULL, 'ChoXacNhan', 15, N'Khách hàng đặt hàng', '2025-12-19T22:25:43'),
(82, 22, 'ChoXacNhan', 'DaXacNhan', 5, N'Đã gọi điện xác nhận với khách', '2025-12-19T22:58:43'),
(83, 22, 'DaXacNhan', 'DangGiao', 4, N'Đã bàn giao cho đơn vị vận chuyển', '2025-12-20T07:58:43'),
(84, 22, 'DangGiao', 'DaGiao', 4, N'Giao hàng thành công', '2025-12-21T23:58:43'),
(85, 23, NULL, 'ChoXacNhan', 25, N'Khách hàng đặt hàng', '2025-12-21T11:39:56'),
(86, 23, 'ChoXacNhan', 'DaXacNhan', 4, N'Đã gọi điện xác nhận với khách', '2025-12-21T14:47:56'),
(87, 23, 'DaXacNhan', 'DangGiao', 4, N'Đã bàn giao cho đơn vị vận chuyển', '2025-12-22T03:47:56'),
(88, 23, 'DangGiao', 'DaGiao', 4, N'Giao hàng thành công', '2025-12-23T06:47:56'),
(89, 24, NULL, 'ChoXacNhan', 9, N'Khách hàng đặt hàng', '2025-12-21T14:37:31'),
(90, 24, 'ChoXacNhan', 'DaXacNhan', 6, N'Đã gọi điện xác nhận với khách', '2025-12-21T18:50:31'),
(91, 24, 'DaXacNhan', 'DangGiao', 5, N'Đã bàn giao cho đơn vị vận chuyển', '2025-12-22T21:50:31'),
(92, 24, 'DangGiao', 'DaGiao', 5, N'Giao hàng thành công', '2025-12-24T02:50:31'),
(93, 25, NULL, 'ChoXacNhan', 26, N'Khách hàng đặt hàng', '2025-12-24T19:59:53'),
(94, 25, 'ChoXacNhan', 'DaXacNhan', 5, N'Đã gọi điện xác nhận với khách', '2025-12-24T22:34:53'),
(95, 25, 'DaXacNhan', 'DangGiao', 6, N'Đã bàn giao cho đơn vị vận chuyển', '2025-12-25T21:34:53'),
(96, 25, 'DangGiao', 'DaGiao', 6, N'Giao hàng thành công', '2025-12-28T14:34:53'),
(97, 26, NULL, 'ChoXacNhan', 24, N'Khách hàng đặt hàng', '2025-12-24T20:27:16'),
(98, 26, 'ChoXacNhan', 'DaXacNhan', 5, N'Đã gọi điện xác nhận với khách', '2025-12-24T22:47:16'),
(99, 26, 'DaXacNhan', 'DangGiao', 6, N'Đã bàn giao cho đơn vị vận chuyển', '2025-12-25T04:47:16'),
(100, 26, 'DangGiao', 'DaGiao', 6, N'Giao hàng thành công', '2025-12-25T16:47:16'),
(101, 27, NULL, 'ChoXacNhan', 25, N'Khách hàng đặt hàng', '2025-12-26T12:42:19'),
(102, 27, 'ChoXacNhan', 'DaXacNhan', 5, N'Đã gọi điện xác nhận với khách', '2025-12-26T16:50:19'),
(103, 27, 'DaXacNhan', 'DangGiao', 3, N'Đã bàn giao cho đơn vị vận chuyển', '2025-12-27T09:50:19'),
(104, 27, 'DangGiao', 'DaGiao', 3, N'Giao hàng thành công', '2025-12-30T02:50:19'),
(105, 28, NULL, 'ChoXacNhan', 13, N'Khách hàng đặt hàng', '2025-12-28T15:27:35'),
(106, 28, 'ChoXacNhan', 'DaXacNhan', 3, N'Đã gọi điện xác nhận với khách', '2025-12-28T16:22:35'),
(107, 28, 'DaXacNhan', 'DangGiao', 5, N'Đã bàn giao cho đơn vị vận chuyển', '2025-12-29T22:22:35'),
(108, 28, 'DangGiao', 'DaGiao', 5, N'Giao hàng thành công', '2025-12-31T21:22:35'),
(109, 29, NULL, 'ChoXacNhan', 25, N'Khách hàng đặt hàng', '2025-12-29T20:49:13'),
(110, 29, 'ChoXacNhan', 'DaXacNhan', 5, N'Đã gọi điện xác nhận với khách', '2025-12-29T21:29:13'),
(111, 29, 'DaXacNhan', 'DangGiao', 5, N'Đã bàn giao cho đơn vị vận chuyển', '2025-12-30T14:29:13'),
(112, 29, 'DangGiao', 'DaGiao', 5, N'Giao hàng thành công', '2026-01-01T19:29:13'),
(113, 30, NULL, 'ChoXacNhan', 28, N'Khách hàng đặt hàng', '2026-01-01T13:00:39'),
(114, 30, 'ChoXacNhan', 'DaXacNhan', 6, N'Đã gọi điện xác nhận với khách', '2026-01-01T15:10:39'),
(115, 30, 'DaXacNhan', 'DangGiao', 6, N'Đã bàn giao cho đơn vị vận chuyển', '2026-01-02T14:10:39'),
(116, 30, 'DangGiao', 'DaGiao', 6, N'Giao hàng thành công', '2026-01-05T01:10:39'),
(117, 31, NULL, 'ChoXacNhan', 20, N'Khách hàng đặt hàng', '2026-01-05T13:35:00'),
(118, 31, 'ChoXacNhan', 'DaXacNhan', 3, N'Đã gọi điện xác nhận với khách', '2026-01-05T14:16:00'),
(119, 31, 'DaXacNhan', 'DangGiao', 4, N'Đã bàn giao cho đơn vị vận chuyển', '2026-01-06T00:16:00'),
(120, 31, 'DangGiao', 'DaGiao', 4, N'Giao hàng thành công', '2026-01-06T23:16:00');
INSERT INTO LichSuDonHang (MaLichSu, MaDonHang, TrangThaiCu, TrangThaiMoi, MaTaiKhoan, GhiChu, ThoiGian) VALUES
(121, 32, NULL, 'ChoXacNhan', 19, N'Khách hàng đặt hàng', '2026-01-06T13:26:51'),
(122, 32, 'ChoXacNhan', 'DaXacNhan', 4, N'Đã gọi điện xác nhận với khách', '2026-01-06T15:21:51'),
(123, 32, 'DaXacNhan', 'DangGiao', 5, N'Đã bàn giao cho đơn vị vận chuyển', '2026-01-06T22:21:51'),
(124, 32, 'DangGiao', 'DaGiao', 5, N'Giao hàng thành công', '2026-01-08T03:21:51'),
(125, 33, NULL, 'ChoXacNhan', 31, N'Khách hàng đặt hàng', '2026-01-08T14:03:33'),
(126, 33, 'ChoXacNhan', 'DaXacNhan', 4, N'Đã gọi điện xác nhận với khách', '2026-01-08T14:29:33'),
(127, 33, 'DaXacNhan', 'DangGiao', 5, N'Đã bàn giao cho đơn vị vận chuyển', '2026-01-09T19:29:33'),
(128, 33, 'DangGiao', 'DaGiao', 5, N'Giao hàng thành công', '2026-01-10T21:29:33'),
(129, 34, NULL, 'ChoXacNhan', 15, N'Khách hàng đặt hàng', '2026-01-08T22:06:31'),
(130, 34, 'ChoXacNhan', 'DaXacNhan', 3, N'Đã gọi điện xác nhận với khách', '2026-01-09T00:09:31'),
(131, 34, 'DaXacNhan', 'DangGiao', 4, N'Đã bàn giao cho đơn vị vận chuyển', '2026-01-09T12:09:31'),
(132, 34, 'DangGiao', 'DaGiao', 4, N'Giao hàng thành công', '2026-01-11T19:09:31'),
(133, 35, NULL, 'ChoXacNhan', 24, N'Khách hàng đặt hàng', '2026-01-09T21:24:08'),
(134, 35, 'ChoXacNhan', 'DaXacNhan', 6, N'Đã gọi điện xác nhận với khách', '2026-01-10T00:21:08'),
(135, 35, 'DaXacNhan', 'DangGiao', 3, N'Đã bàn giao cho đơn vị vận chuyển', '2026-01-10T17:21:08'),
(136, 35, 'DangGiao', 'DaGiao', 3, N'Giao hàng thành công', '2026-01-11T23:21:08'),
(137, 36, NULL, 'ChoXacNhan', 29, N'Khách hàng đặt hàng', '2026-01-13T15:58:42'),
(138, 36, 'ChoXacNhan', 'DaXacNhan', 6, N'Đã gọi điện xác nhận với khách', '2026-01-13T18:45:42'),
(139, 36, 'DaXacNhan', 'DangGiao', 4, N'Đã bàn giao cho đơn vị vận chuyển', '2026-01-14T00:45:42'),
(140, 36, 'DangGiao', 'DaGiao', 4, N'Giao hàng thành công', '2026-01-14T19:45:42'),
(141, 37, NULL, 'ChoXacNhan', 22, N'Khách hàng đặt hàng', '2026-01-19T14:10:23'),
(142, 37, 'ChoXacNhan', 'DaXacNhan', 3, N'Đã gọi điện xác nhận với khách', '2026-01-19T17:32:23'),
(143, 37, 'DaXacNhan', 'DangGiao', 5, N'Đã bàn giao cho đơn vị vận chuyển', '2026-01-20T22:32:23'),
(144, 37, 'DangGiao', 'DaGiao', 5, N'Giao hàng thành công', '2026-01-21T12:32:23'),
(145, 38, NULL, 'ChoXacNhan', 9, N'Khách hàng đặt hàng', '2026-01-20T11:27:22'),
(146, 38, 'ChoXacNhan', 'DaXacNhan', 4, N'Đã gọi điện xác nhận với khách', '2026-01-20T14:06:22'),
(147, 38, 'DaXacNhan', 'DangGiao', 4, N'Đã bàn giao cho đơn vị vận chuyển', '2026-01-20T21:06:22'),
(148, 38, 'DangGiao', 'DaGiao', 4, N'Giao hàng thành công', '2026-01-22T15:06:22'),
(149, 39, NULL, 'ChoXacNhan', 10, N'Khách hàng đặt hàng', '2026-01-20T14:59:58'),
(150, 39, 'ChoXacNhan', 'DaXacNhan', 4, N'Đã gọi điện xác nhận với khách', '2026-01-20T17:02:58'),
(151, 39, 'DaXacNhan', 'DangGiao', 6, N'Đã bàn giao cho đơn vị vận chuyển', '2026-01-21T10:02:58'),
(152, 39, 'DangGiao', 'DaGiao', 6, N'Giao hàng thành công', '2026-01-23T03:02:58'),
(153, 40, NULL, 'ChoXacNhan', 28, N'Khách hàng đặt hàng', '2026-01-21T08:51:08'),
(154, 40, 'ChoXacNhan', 'DaXacNhan', 5, N'Đã gọi điện xác nhận với khách', '2026-01-21T13:30:08'),
(155, 40, 'DaXacNhan', 'DangGiao', 6, N'Đã bàn giao cho đơn vị vận chuyển', '2026-01-21T18:30:08'),
(156, 40, 'DangGiao', 'DaGiao', 6, N'Giao hàng thành công', '2026-01-23T03:30:08'),
(157, 41, NULL, 'ChoXacNhan', 8, N'Khách hàng đặt hàng', '2026-01-21T14:16:54'),
(158, 41, 'ChoXacNhan', 'DaXacNhan', 4, N'Đã gọi điện xác nhận với khách', '2026-01-21T17:40:54'),
(159, 41, 'DaXacNhan', 'DangGiao', 4, N'Đã bàn giao cho đơn vị vận chuyển', '2026-01-22T15:40:54'),
(160, 41, 'DangGiao', 'DaGiao', 4, N'Giao hàng thành công', '2026-01-24T12:40:54');
INSERT INTO LichSuDonHang (MaLichSu, MaDonHang, TrangThaiCu, TrangThaiMoi, MaTaiKhoan, GhiChu, ThoiGian) VALUES
(161, 42, NULL, 'ChoXacNhan', 12, N'Khách hàng đặt hàng', '2026-01-25T08:36:22'),
(162, 42, 'ChoXacNhan', 'DaXacNhan', 3, N'Đã gọi điện xác nhận với khách', '2026-01-25T10:46:22'),
(163, 42, 'DaXacNhan', 'DangGiao', 4, N'Đã bàn giao cho đơn vị vận chuyển', '2026-01-26T00:46:22'),
(164, 42, 'DangGiao', 'DaHuy', 3, N'Giao hàng không thành công 3 lần', '2026-01-26T10:21:22'),
(165, 43, NULL, 'ChoXacNhan', 13, N'Khách hàng đặt hàng', '2026-01-26T22:07:03'),
(166, 43, 'ChoXacNhan', 'DaXacNhan', 3, N'Đã gọi điện xác nhận với khách', '2026-01-27T01:14:03'),
(167, 43, 'DaXacNhan', 'DangGiao', 4, N'Đã bàn giao cho đơn vị vận chuyển', '2026-01-27T05:14:03'),
(168, 43, 'DangGiao', 'DaGiao', 4, N'Giao hàng thành công', '2026-01-30T04:14:03'),
(169, 44, NULL, 'ChoXacNhan', 7, N'Khách hàng đặt hàng', '2026-01-28T12:44:15'),
(170, 44, 'ChoXacNhan', 'DaXacNhan', 5, N'Đã gọi điện xác nhận với khách', '2026-01-28T16:26:15'),
(171, 44, 'DaXacNhan', 'DangGiao', 4, N'Đã bàn giao cho đơn vị vận chuyển', '2026-01-29T18:26:15'),
(172, 44, 'DangGiao', 'DaGiao', 4, N'Giao hàng thành công', '2026-01-31T17:26:15'),
(173, 45, NULL, 'ChoXacNhan', 18, N'Khách hàng đặt hàng', '2026-01-29T13:16:54'),
(174, 45, 'ChoXacNhan', 'DaHuy', 18, N'Không còn nhu cầu mua', '2026-01-29T21:09:54'),
(175, 46, NULL, 'ChoXacNhan', 12, N'Khách hàng đặt hàng', '2026-01-29T20:17:52'),
(176, 46, 'ChoXacNhan', 'DaXacNhan', 3, N'Đã gọi điện xác nhận với khách', '2026-01-29T21:03:52'),
(177, 46, 'DaXacNhan', 'DangGiao', 4, N'Đã bàn giao cho đơn vị vận chuyển', '2026-01-30T20:03:52'),
(178, 46, 'DangGiao', 'DaGiao', 4, N'Giao hàng thành công', '2026-02-02T07:03:52'),
(179, 47, NULL, 'ChoXacNhan', 27, N'Khách hàng đặt hàng', '2026-01-30T11:36:45'),
(180, 47, 'ChoXacNhan', 'DaXacNhan', 3, N'Đã gọi điện xác nhận với khách', '2026-01-30T14:45:45'),
(181, 47, 'DaXacNhan', 'DangGiao', 6, N'Đã bàn giao cho đơn vị vận chuyển', '2026-01-30T20:45:45'),
(182, 47, 'DangGiao', 'DaGiao', 6, N'Giao hàng thành công', '2026-02-02T07:45:45'),
(183, 48, NULL, 'ChoXacNhan', 20, N'Khách hàng đặt hàng', '2026-01-30T13:20:33'),
(184, 48, 'ChoXacNhan', 'DaXacNhan', 3, N'Đã gọi điện xác nhận với khách', '2026-01-30T16:50:33'),
(185, 48, 'DaXacNhan', 'DangGiao', 4, N'Đã bàn giao cho đơn vị vận chuyển', '2026-01-31T05:50:33'),
(186, 48, 'DangGiao', 'DaGiao', 4, N'Giao hàng thành công', '2026-02-01T07:50:33'),
(187, 49, NULL, 'ChoXacNhan', 11, N'Khách hàng đặt hàng', '2026-01-30T21:36:11'),
(188, 49, 'ChoXacNhan', 'DaXacNhan', 4, N'Đã gọi điện xác nhận với khách', '2026-01-30T23:27:11'),
(189, 49, 'DaXacNhan', 'DangGiao', 6, N'Đã bàn giao cho đơn vị vận chuyển', '2026-01-31T08:27:11'),
(190, 49, 'DangGiao', 'DaGiao', 6, N'Giao hàng thành công', '2026-02-03T03:27:11'),
(191, 50, NULL, 'ChoXacNhan', 31, N'Khách hàng đặt hàng', '2026-02-04T21:08:36'),
(192, 50, 'ChoXacNhan', 'DaXacNhan', 3, N'Đã gọi điện xác nhận với khách', '2026-02-04T22:26:36'),
(193, 50, 'DaXacNhan', 'DangGiao', 3, N'Đã bàn giao cho đơn vị vận chuyển', '2026-02-05T17:26:36'),
(194, 50, 'DangGiao', 'DaGiao', 3, N'Giao hàng thành công', '2026-02-08T07:26:36'),
(195, 51, NULL, 'ChoXacNhan', 11, N'Khách hàng đặt hàng', '2026-02-06T15:28:16'),
(196, 51, 'ChoXacNhan', 'DaXacNhan', 5, N'Đã gọi điện xác nhận với khách', '2026-02-06T17:02:16'),
(197, 51, 'DaXacNhan', 'DangGiao', 3, N'Đã bàn giao cho đơn vị vận chuyển', '2026-02-07T22:02:16'),
(198, 51, 'DangGiao', 'DaGiao', 3, N'Giao hàng thành công', '2026-02-09T07:02:16'),
(199, 52, NULL, 'ChoXacNhan', 15, N'Khách hàng đặt hàng', '2026-02-08T14:28:33'),
(200, 52, 'ChoXacNhan', 'DaXacNhan', 6, N'Đã gọi điện xác nhận với khách', '2026-02-08T15:56:33');
INSERT INTO LichSuDonHang (MaLichSu, MaDonHang, TrangThaiCu, TrangThaiMoi, MaTaiKhoan, GhiChu, ThoiGian) VALUES
(201, 52, 'DaXacNhan', 'DangGiao', 6, N'Đã bàn giao cho đơn vị vận chuyển', '2026-02-08T19:56:33'),
(202, 52, 'DangGiao', 'DaGiao', 6, N'Giao hàng thành công', '2026-02-09T18:56:33'),
(203, 53, NULL, 'ChoXacNhan', 10, N'Khách hàng đặt hàng', '2026-02-08T20:28:17'),
(204, 53, 'ChoXacNhan', 'DaXacNhan', 3, N'Đã gọi điện xác nhận với khách', '2026-02-08T21:40:17'),
(205, 53, 'DaXacNhan', 'DangGiao', 3, N'Đã bàn giao cho đơn vị vận chuyển', '2026-02-10T02:40:17'),
(206, 53, 'DangGiao', 'DaGiao', 3, N'Giao hàng thành công', '2026-02-12T21:40:17'),
(207, 54, NULL, 'ChoXacNhan', 20, N'Khách hàng đặt hàng', '2026-02-09T13:51:43'),
(208, 54, 'ChoXacNhan', 'DaXacNhan', 6, N'Đã gọi điện xác nhận với khách', '2026-02-09T17:50:43'),
(209, 54, 'DaXacNhan', 'DangGiao', 6, N'Đã bàn giao cho đơn vị vận chuyển', '2026-02-10T16:50:43'),
(210, 54, 'DangGiao', 'DaGiao', 6, N'Giao hàng thành công', '2026-02-12T08:50:43'),
(211, 55, NULL, 'ChoXacNhan', 25, N'Khách hàng đặt hàng', '2026-02-09T14:07:08'),
(212, 55, 'ChoXacNhan', 'DaXacNhan', 5, N'Đã gọi điện xác nhận với khách', '2026-02-09T14:45:08'),
(213, 55, 'DaXacNhan', 'DangGiao', 4, N'Đã bàn giao cho đơn vị vận chuyển', '2026-02-09T20:45:08'),
(214, 55, 'DangGiao', 'DaGiao', 4, N'Giao hàng thành công', '2026-02-10T21:45:08'),
(215, 56, NULL, 'ChoXacNhan', 10, N'Khách hàng đặt hàng', '2026-02-09T20:33:37'),
(216, 56, 'ChoXacNhan', 'DaXacNhan', 3, N'Đã gọi điện xác nhận với khách', '2026-02-09T20:57:37'),
(217, 56, 'DaXacNhan', 'DangGiao', 5, N'Đã bàn giao cho đơn vị vận chuyển', '2026-02-10T08:57:37'),
(218, 56, 'DangGiao', 'DaGiao', 5, N'Giao hàng thành công', '2026-02-13T00:57:37'),
(219, 57, NULL, 'ChoXacNhan', 23, N'Khách hàng đặt hàng', '2026-02-11T13:20:46'),
(220, 57, 'ChoXacNhan', 'DaXacNhan', 4, N'Đã gọi điện xác nhận với khách', '2026-02-11T14:59:46'),
(221, 57, 'DaXacNhan', 'DangGiao', 5, N'Đã bàn giao cho đơn vị vận chuyển', '2026-02-11T23:59:46'),
(222, 57, 'DangGiao', 'DaGiao', 5, N'Giao hàng thành công', '2026-02-14T12:59:46'),
(223, 58, NULL, 'ChoXacNhan', 10, N'Khách hàng đặt hàng', '2026-02-12T10:54:10'),
(224, 58, 'ChoXacNhan', 'DaXacNhan', 4, N'Đã gọi điện xác nhận với khách', '2026-02-12T11:36:10'),
(225, 58, 'DaXacNhan', 'DangGiao', 6, N'Đã bàn giao cho đơn vị vận chuyển', '2026-02-12T19:36:10'),
(226, 58, 'DangGiao', 'DaGiao', 6, N'Giao hàng thành công', '2026-02-15T04:36:10'),
(227, 59, NULL, 'ChoXacNhan', 25, N'Khách hàng đặt hàng', '2026-02-13T14:00:23'),
(228, 59, 'ChoXacNhan', 'DaHuy', 25, N'Đặt nhầm số lượng', '2026-02-13T17:47:23'),
(229, 60, NULL, 'ChoXacNhan', 22, N'Khách hàng đặt hàng', '2026-02-14T14:00:08'),
(230, 60, 'ChoXacNhan', 'DaXacNhan', 5, N'Đã gọi điện xác nhận với khách', '2026-02-14T16:45:08'),
(231, 60, 'DaXacNhan', 'DangGiao', 6, N'Đã bàn giao cho đơn vị vận chuyển', '2026-02-15T16:45:08'),
(232, 60, 'DangGiao', 'DaGiao', 6, N'Giao hàng thành công', '2026-02-16T03:45:08'),
(233, 61, NULL, 'ChoXacNhan', 8, N'Khách hàng đặt hàng', '2026-02-15T10:08:54'),
(234, 61, 'ChoXacNhan', 'DaXacNhan', 5, N'Đã gọi điện xác nhận với khách', '2026-02-15T14:53:54'),
(235, 61, 'DaXacNhan', 'DaHuy', 3, N'Khách yêu cầu hủy qua tổng đài', '2026-02-15T23:24:54'),
(236, 62, NULL, 'ChoXacNhan', 17, N'Khách hàng đặt hàng', '2026-02-16T12:05:00'),
(237, 62, 'ChoXacNhan', 'DaXacNhan', 4, N'Đã gọi điện xác nhận với khách', '2026-02-16T14:51:00'),
(238, 62, 'DaXacNhan', 'DangGiao', 3, N'Đã bàn giao cho đơn vị vận chuyển', '2026-02-17T12:51:00'),
(239, 62, 'DangGiao', 'DaGiao', 3, N'Giao hàng thành công', '2026-02-20T03:51:00'),
(240, 63, NULL, 'ChoXacNhan', 20, N'Khách hàng đặt hàng', '2026-02-19T11:17:44');
INSERT INTO LichSuDonHang (MaLichSu, MaDonHang, TrangThaiCu, TrangThaiMoi, MaTaiKhoan, GhiChu, ThoiGian) VALUES
(241, 63, 'ChoXacNhan', 'DaXacNhan', 3, N'Đã gọi điện xác nhận với khách', '2026-02-19T12:30:44'),
(242, 63, 'DaXacNhan', 'DangGiao', 6, N'Đã bàn giao cho đơn vị vận chuyển', '2026-02-20T11:30:44'),
(243, 63, 'DangGiao', 'DaGiao', 6, N'Giao hàng thành công', '2026-02-21T22:30:44'),
(244, 64, NULL, 'ChoXacNhan', 22, N'Khách hàng đặt hàng', '2026-02-20T22:19:22'),
(245, 64, 'ChoXacNhan', 'DaXacNhan', 6, N'Đã gọi điện xác nhận với khách', '2026-02-21T00:41:22'),
(246, 64, 'DaXacNhan', 'DangGiao', 6, N'Đã bàn giao cho đơn vị vận chuyển', '2026-02-21T14:41:22'),
(247, 64, 'DangGiao', 'DaGiao', 6, N'Giao hàng thành công', '2026-02-23T22:41:22'),
(248, 65, NULL, 'ChoXacNhan', 17, N'Khách hàng đặt hàng', '2026-03-01T15:08:06'),
(249, 65, 'ChoXacNhan', 'DaXacNhan', 5, N'Đã gọi điện xác nhận với khách', '2026-03-01T16:48:06'),
(250, 65, 'DaXacNhan', 'DangGiao', 6, N'Đã bàn giao cho đơn vị vận chuyển', '2026-03-02T15:48:06'),
(251, 65, 'DangGiao', 'DaGiao', 6, N'Giao hàng thành công', '2026-03-04T13:48:06'),
(252, 66, NULL, 'ChoXacNhan', 32, N'Khách hàng đặt hàng', '2026-03-07T22:51:49'),
(253, 66, 'ChoXacNhan', 'DaXacNhan', 4, N'Đã gọi điện xác nhận với khách', '2026-03-07T23:38:49'),
(254, 66, 'DaXacNhan', 'DangGiao', 4, N'Đã bàn giao cho đơn vị vận chuyển', '2026-03-08T06:38:49'),
(255, 66, 'DangGiao', 'DaGiao', 4, N'Giao hàng thành công', '2026-03-10T05:38:49'),
(256, 67, NULL, 'ChoXacNhan', 28, N'Khách hàng đặt hàng', '2026-03-10T08:05:04'),
(257, 67, 'ChoXacNhan', 'DaXacNhan', 3, N'Đã gọi điện xác nhận với khách', '2026-03-10T11:12:04'),
(258, 67, 'DaXacNhan', 'DangGiao', 5, N'Đã bàn giao cho đơn vị vận chuyển', '2026-03-11T04:12:04'),
(259, 67, 'DangGiao', 'DaGiao', 5, N'Giao hàng thành công', '2026-03-12T16:12:04'),
(260, 68, NULL, 'ChoXacNhan', 35, N'Khách hàng đặt hàng', '2026-03-11T22:26:51'),
(261, 68, 'ChoXacNhan', 'DaXacNhan', 3, N'Đã gọi điện xác nhận với khách', '2026-03-12T01:54:51'),
(262, 68, 'DaXacNhan', 'DangGiao', 3, N'Đã bàn giao cho đơn vị vận chuyển', '2026-03-12T06:54:51'),
(263, 68, 'DangGiao', 'DaGiao', 3, N'Giao hàng thành công', '2026-03-13T00:54:51'),
(264, 69, NULL, 'ChoXacNhan', 27, N'Khách hàng đặt hàng', '2026-03-13T09:29:03'),
(265, 69, 'ChoXacNhan', 'DaHuy', 27, N'Không còn nhu cầu mua', '2026-03-13T11:26:03'),
(266, 70, NULL, 'ChoXacNhan', 22, N'Khách hàng đặt hàng', '2026-03-13T20:50:03'),
(267, 70, 'ChoXacNhan', 'DaXacNhan', 4, N'Đã gọi điện xác nhận với khách', '2026-03-14T01:04:03'),
(268, 70, 'DaXacNhan', 'DangGiao', 6, N'Đã bàn giao cho đơn vị vận chuyển', '2026-03-14T18:04:03'),
(269, 70, 'DangGiao', 'DaGiao', 6, N'Giao hàng thành công', '2026-03-16T10:04:03'),
(270, 71, NULL, 'ChoXacNhan', 36, N'Khách hàng đặt hàng', '2026-03-18T12:51:52'),
(271, 71, 'ChoXacNhan', 'DaXacNhan', 3, N'Đã gọi điện xác nhận với khách', '2026-03-18T13:20:52'),
(272, 71, 'DaXacNhan', 'DangGiao', 3, N'Đã bàn giao cho đơn vị vận chuyển', '2026-03-19T17:20:52'),
(273, 71, 'DangGiao', 'DaGiao', 3, N'Giao hàng thành công', '2026-03-21T23:20:52'),
(274, 72, NULL, 'ChoXacNhan', 22, N'Khách hàng đặt hàng', '2026-03-20T10:16:54'),
(275, 72, 'ChoXacNhan', 'DaXacNhan', 3, N'Đã gọi điện xác nhận với khách', '2026-03-20T13:57:54'),
(276, 72, 'DaXacNhan', 'DangGiao', 6, N'Đã bàn giao cho đơn vị vận chuyển', '2026-03-21T16:57:54'),
(277, 72, 'DangGiao', 'DaGiao', 6, N'Giao hàng thành công', '2026-03-24T08:57:54'),
(278, 73, NULL, 'ChoXacNhan', 31, N'Khách hàng đặt hàng', '2026-03-21T10:16:57'),
(279, 73, 'ChoXacNhan', 'DaXacNhan', 6, N'Đã gọi điện xác nhận với khách', '2026-03-21T14:56:57'),
(280, 73, 'DaXacNhan', 'DangGiao', 5, N'Đã bàn giao cho đơn vị vận chuyển', '2026-03-21T23:56:57');
INSERT INTO LichSuDonHang (MaLichSu, MaDonHang, TrangThaiCu, TrangThaiMoi, MaTaiKhoan, GhiChu, ThoiGian) VALUES
(281, 73, 'DangGiao', 'DaGiao', 5, N'Giao hàng thành công', '2026-03-22T09:56:57'),
(282, 74, NULL, 'ChoXacNhan', 12, N'Khách hàng đặt hàng', '2026-03-30T21:40:38'),
(283, 74, 'ChoXacNhan', 'DaXacNhan', 4, N'Đã gọi điện xác nhận với khách', '2026-03-30T23:53:38'),
(284, 74, 'DaXacNhan', 'DangGiao', 6, N'Đã bàn giao cho đơn vị vận chuyển', '2026-03-31T23:53:38'),
(285, 74, 'DangGiao', 'DaHuy', 5, N'Khách từ chối nhận hàng khi giao', '2026-04-01T09:22:38'),
(286, 75, NULL, 'ChoXacNhan', 17, N'Khách hàng đặt hàng', '2026-04-02T19:23:59'),
(287, 75, 'ChoXacNhan', 'DaXacNhan', 4, N'Đã gọi điện xác nhận với khách', '2026-04-02T22:34:59'),
(288, 75, 'DaXacNhan', 'DangGiao', 3, N'Đã bàn giao cho đơn vị vận chuyển', '2026-04-03T15:34:59'),
(289, 75, 'DangGiao', 'DaGiao', 3, N'Giao hàng thành công', '2026-04-04T11:34:59'),
(290, 76, NULL, 'ChoXacNhan', 35, N'Khách hàng đặt hàng', '2026-04-04T11:37:40'),
(291, 76, 'ChoXacNhan', 'DaXacNhan', 3, N'Đã gọi điện xác nhận với khách', '2026-04-04T13:11:40'),
(292, 76, 'DaXacNhan', 'DangGiao', 3, N'Đã bàn giao cho đơn vị vận chuyển', '2026-04-04T20:11:40'),
(293, 76, 'DangGiao', 'DaGiao', 3, N'Giao hàng thành công', '2026-04-07T09:11:40'),
(294, 77, NULL, 'ChoXacNhan', 17, N'Khách hàng đặt hàng', '2026-04-08T22:53:26'),
(295, 77, 'ChoXacNhan', 'DaXacNhan', 3, N'Đã gọi điện xác nhận với khách', '2026-04-09T03:18:26'),
(296, 77, 'DaXacNhan', 'DangGiao', 4, N'Đã bàn giao cho đơn vị vận chuyển', '2026-04-09T14:18:26'),
(297, 77, 'DangGiao', 'DaGiao', 4, N'Giao hàng thành công', '2026-04-10T10:18:26'),
(298, 78, NULL, 'ChoXacNhan', 41, N'Khách hàng đặt hàng', '2026-04-13T11:00:15'),
(299, 78, 'ChoXacNhan', 'DaXacNhan', 4, N'Đã gọi điện xác nhận với khách', '2026-04-13T14:00:15'),
(300, 78, 'DaXacNhan', 'DangGiao', 5, N'Đã bàn giao cho đơn vị vận chuyển', '2026-04-14T09:00:15'),
(301, 78, 'DangGiao', 'DaGiao', 5, N'Giao hàng thành công', '2026-04-15T18:00:15'),
(302, 79, NULL, 'ChoXacNhan', 35, N'Khách hàng đặt hàng', '2026-04-14T12:20:26'),
(303, 79, 'ChoXacNhan', 'DaXacNhan', 6, N'Đã gọi điện xác nhận với khách', '2026-04-14T14:35:26'),
(304, 79, 'DaXacNhan', 'DangGiao', 5, N'Đã bàn giao cho đơn vị vận chuyển', '2026-04-15T04:35:26'),
(305, 79, 'DangGiao', 'DaGiao', 5, N'Giao hàng thành công', '2026-04-16T17:35:26'),
(306, 80, NULL, 'ChoXacNhan', 35, N'Khách hàng đặt hàng', '2026-04-18T19:34:10'),
(307, 80, 'ChoXacNhan', 'DaXacNhan', 3, N'Đã gọi điện xác nhận với khách', '2026-04-18T20:24:10'),
(308, 80, 'DaXacNhan', 'DangGiao', 6, N'Đã bàn giao cho đơn vị vận chuyển', '2026-04-19T19:24:10'),
(309, 80, 'DangGiao', 'DaGiao', 6, N'Giao hàng thành công', '2026-04-22T09:24:10'),
(310, 81, NULL, 'ChoXacNhan', 17, N'Khách hàng đặt hàng', '2026-04-18T20:45:10'),
(311, 81, 'ChoXacNhan', 'DaXacNhan', 4, N'Đã gọi điện xác nhận với khách', '2026-04-19T01:42:10'),
(312, 81, 'DaXacNhan', 'DangGiao', 5, N'Đã bàn giao cho đơn vị vận chuyển', '2026-04-19T16:42:10'),
(313, 81, 'DangGiao', 'DaGiao', 5, N'Giao hàng thành công', '2026-04-21T19:42:10'),
(314, 82, NULL, 'ChoXacNhan', 37, N'Khách hàng đặt hàng', '2026-04-19T20:22:27'),
(315, 82, 'ChoXacNhan', 'DaXacNhan', 3, N'Đã gọi điện xác nhận với khách', '2026-04-19T23:20:27'),
(316, 82, 'DaXacNhan', 'DangGiao', 3, N'Đã bàn giao cho đơn vị vận chuyển', '2026-04-20T12:20:27'),
(317, 82, 'DangGiao', 'DaGiao', 3, N'Giao hàng thành công', '2026-04-21T13:20:27'),
(318, 83, NULL, 'ChoXacNhan', 18, N'Khách hàng đặt hàng', '2026-04-19T21:57:25'),
(319, 83, 'ChoXacNhan', 'DaXacNhan', 6, N'Đã gọi điện xác nhận với khách', '2026-04-20T01:53:25'),
(320, 83, 'DaXacNhan', 'DaHuy', 3, N'Khách hàng không nghe máy sau 3 lần liên hệ xác nhận', '2026-04-20T08:10:25');
INSERT INTO LichSuDonHang (MaLichSu, MaDonHang, TrangThaiCu, TrangThaiMoi, MaTaiKhoan, GhiChu, ThoiGian) VALUES
(321, 84, NULL, 'ChoXacNhan', 41, N'Khách hàng đặt hàng', '2026-04-21T21:25:04'),
(322, 84, 'ChoXacNhan', 'DaXacNhan', 3, N'Đã gọi điện xác nhận với khách', '2026-04-21T23:16:04'),
(323, 84, 'DaXacNhan', 'DangGiao', 6, N'Đã bàn giao cho đơn vị vận chuyển', '2026-04-22T18:16:04'),
(324, 84, 'DangGiao', 'DaGiao', 6, N'Giao hàng thành công', '2026-04-23T21:16:04'),
(325, 85, NULL, 'ChoXacNhan', 32, N'Khách hàng đặt hàng', '2026-04-27T11:26:00'),
(326, 85, 'ChoXacNhan', 'DaXacNhan', 5, N'Đã gọi điện xác nhận với khách', '2026-04-27T16:18:00'),
(327, 85, 'DaXacNhan', 'DangGiao', 3, N'Đã bàn giao cho đơn vị vận chuyển', '2026-04-28T09:18:00'),
(328, 85, 'DangGiao', 'DaGiao', 3, N'Giao hàng thành công', '2026-04-30T12:18:00'),
(329, 86, NULL, 'ChoXacNhan', 22, N'Khách hàng đặt hàng', '2026-04-29T12:43:02'),
(330, 86, 'ChoXacNhan', 'DaXacNhan', 3, N'Đã gọi điện xác nhận với khách', '2026-04-29T15:53:02'),
(331, 86, 'DaXacNhan', 'DangGiao', 5, N'Đã bàn giao cho đơn vị vận chuyển', '2026-04-30T01:53:02'),
(332, 86, 'DangGiao', 'DaGiao', 5, N'Giao hàng thành công', '2026-05-02T23:53:02'),
(333, 87, NULL, 'ChoXacNhan', 34, N'Khách hàng đặt hàng', '2026-04-29T15:44:41'),
(334, 87, 'ChoXacNhan', 'DaXacNhan', 5, N'Đã gọi điện xác nhận với khách', '2026-04-29T17:00:41'),
(335, 87, 'DaXacNhan', 'DangGiao', 6, N'Đã bàn giao cho đơn vị vận chuyển', '2026-04-30T03:00:41'),
(336, 87, 'DangGiao', 'DaGiao', 6, N'Giao hàng thành công', '2026-05-02T10:00:41'),
(337, 88, NULL, 'ChoXacNhan', 12, N'Khách hàng đặt hàng', '2026-04-30T13:48:08'),
(338, 88, 'ChoXacNhan', 'DaXacNhan', 3, N'Đã gọi điện xác nhận với khách', '2026-04-30T14:46:08'),
(339, 88, 'DaXacNhan', 'DangGiao', 5, N'Đã bàn giao cho đơn vị vận chuyển', '2026-04-30T18:46:08'),
(340, 88, 'DangGiao', 'DaGiao', 5, N'Giao hàng thành công', '2026-05-01T12:46:08'),
(341, 89, NULL, 'ChoXacNhan', 43, N'Khách hàng đặt hàng', '2026-05-01T14:13:09'),
(342, 89, 'ChoXacNhan', 'DaXacNhan', 4, N'Đã gọi điện xác nhận với khách', '2026-05-01T18:05:09'),
(343, 89, 'DaXacNhan', 'DangGiao', 6, N'Đã bàn giao cho đơn vị vận chuyển', '2026-05-02T21:05:09'),
(344, 89, 'DangGiao', 'DaGiao', 6, N'Giao hàng thành công', '2026-05-04T20:05:09'),
(345, 90, NULL, 'ChoXacNhan', 7, N'Khách hàng đặt hàng', '2026-05-01T15:06:22'),
(346, 90, 'ChoXacNhan', 'DaXacNhan', 5, N'Đã gọi điện xác nhận với khách', '2026-05-01T16:17:22'),
(347, 90, 'DaXacNhan', 'DangGiao', 4, N'Đã bàn giao cho đơn vị vận chuyển', '2026-05-02T21:17:22'),
(348, 90, 'DangGiao', 'DaGiao', 4, N'Giao hàng thành công', '2026-05-05T16:17:22'),
(349, 91, NULL, 'ChoXacNhan', 15, N'Khách hàng đặt hàng', '2026-05-02T22:52:15'),
(350, 91, 'ChoXacNhan', 'DaXacNhan', 6, N'Đã gọi điện xác nhận với khách', '2026-05-02T23:26:15'),
(351, 91, 'DaXacNhan', 'DangGiao', 5, N'Đã bàn giao cho đơn vị vận chuyển', '2026-05-04T05:26:15'),
(352, 91, 'DangGiao', 'DaGiao', 5, N'Giao hàng thành công', '2026-05-06T10:26:15'),
(353, 92, NULL, 'ChoXacNhan', 35, N'Khách hàng đặt hàng', '2026-05-04T20:19:58'),
(354, 92, 'ChoXacNhan', 'DaXacNhan', 6, N'Đã gọi điện xác nhận với khách', '2026-05-04T20:40:58'),
(355, 92, 'DaXacNhan', 'DangGiao', 6, N'Đã bàn giao cho đơn vị vận chuyển', '2026-05-05T04:40:58'),
(356, 92, 'DangGiao', 'DaGiao', 6, N'Giao hàng thành công', '2026-05-06T05:40:58'),
(357, 93, NULL, 'ChoXacNhan', 41, N'Khách hàng đặt hàng', '2026-05-05T15:39:53'),
(358, 93, 'ChoXacNhan', 'DaXacNhan', 6, N'Đã gọi điện xác nhận với khách', '2026-05-05T16:37:53'),
(359, 93, 'DaXacNhan', 'DangGiao', 4, N'Đã bàn giao cho đơn vị vận chuyển', '2026-05-06T04:37:53'),
(360, 93, 'DangGiao', 'DaGiao', 4, N'Giao hàng thành công', '2026-05-06T22:37:53');
INSERT INTO LichSuDonHang (MaLichSu, MaDonHang, TrangThaiCu, TrangThaiMoi, MaTaiKhoan, GhiChu, ThoiGian) VALUES
(361, 94, NULL, 'ChoXacNhan', 15, N'Khách hàng đặt hàng', '2026-05-06T13:43:35'),
(362, 94, 'ChoXacNhan', 'DaXacNhan', 3, N'Đã gọi điện xác nhận với khách', '2026-05-06T14:54:35'),
(363, 94, 'DaXacNhan', 'DangGiao', 6, N'Đã bàn giao cho đơn vị vận chuyển', '2026-05-06T19:54:35'),
(364, 94, 'DangGiao', 'DaGiao', 6, N'Giao hàng thành công', '2026-05-07T20:54:35'),
(365, 95, NULL, 'ChoXacNhan', 37, N'Khách hàng đặt hàng', '2026-05-09T09:07:21'),
(366, 95, 'ChoXacNhan', 'DaXacNhan', 6, N'Đã gọi điện xác nhận với khách', '2026-05-09T11:53:21'),
(367, 95, 'DaXacNhan', 'DangGiao', 6, N'Đã bàn giao cho đơn vị vận chuyển', '2026-05-10T08:53:21'),
(368, 95, 'DangGiao', 'DaGiao', 6, N'Giao hàng thành công', '2026-05-11T03:53:21'),
(369, 96, NULL, 'ChoXacNhan', 20, N'Khách hàng đặt hàng', '2026-05-09T14:16:27'),
(370, 96, 'ChoXacNhan', 'DaXacNhan', 3, N'Đã gọi điện xác nhận với khách', '2026-05-09T16:38:27'),
(371, 96, 'DaXacNhan', 'DangGiao', 4, N'Đã bàn giao cho đơn vị vận chuyển', '2026-05-10T21:38:27'),
(372, 96, 'DangGiao', 'DaGiao', 4, N'Giao hàng thành công', '2026-05-13T13:38:27'),
(373, 97, NULL, 'ChoXacNhan', 37, N'Khách hàng đặt hàng', '2026-05-13T21:58:45'),
(374, 97, 'ChoXacNhan', 'DaXacNhan', 5, N'Đã gọi điện xác nhận với khách', '2026-05-14T01:43:45'),
(375, 97, 'DaXacNhan', 'DangGiao', 4, N'Đã bàn giao cho đơn vị vận chuyển', '2026-05-15T05:43:45'),
(376, 97, 'DangGiao', 'DaGiao', 4, N'Giao hàng thành công', '2026-05-17T08:43:45'),
(377, 98, NULL, 'ChoXacNhan', 41, N'Khách hàng đặt hàng', '2026-05-17T13:15:32'),
(378, 98, 'ChoXacNhan', 'DaXacNhan', 4, N'Đã gọi điện xác nhận với khách', '2026-05-17T13:43:32'),
(379, 98, 'DaXacNhan', 'DangGiao', 3, N'Đã bàn giao cho đơn vị vận chuyển', '2026-05-18T04:43:32'),
(380, 98, 'DangGiao', 'DaGiao', 3, N'Giao hàng thành công', '2026-05-20T16:43:32'),
(381, 99, NULL, 'ChoXacNhan', 15, N'Khách hàng đặt hàng', '2026-05-17T21:30:29'),
(382, 99, 'ChoXacNhan', 'DaXacNhan', 5, N'Đã gọi điện xác nhận với khách', '2026-05-17T23:18:29'),
(383, 99, 'DaXacNhan', 'DangGiao', 4, N'Đã bàn giao cho đơn vị vận chuyển', '2026-05-18T07:18:29'),
(384, 99, 'DangGiao', 'DaGiao', 4, N'Giao hàng thành công', '2026-05-19T14:18:29'),
(385, 100, NULL, 'ChoXacNhan', 26, N'Khách hàng đặt hàng', '2026-05-18T20:41:16'),
(386, 100, 'ChoXacNhan', 'DaXacNhan', 5, N'Đã gọi điện xác nhận với khách', '2026-05-18T21:53:16'),
(387, 100, 'DaXacNhan', 'DangGiao', 5, N'Đã bàn giao cho đơn vị vận chuyển', '2026-05-19T06:53:16'),
(388, 100, 'DangGiao', 'DaGiao', 5, N'Giao hàng thành công', '2026-05-21T20:53:16'),
(389, 101, NULL, 'ChoXacNhan', 15, N'Khách hàng đặt hàng', '2026-05-21T12:31:48'),
(390, 101, 'ChoXacNhan', 'DaXacNhan', 6, N'Đã gọi điện xác nhận với khách', '2026-05-21T15:05:48'),
(391, 101, 'DaXacNhan', 'DangGiao', 5, N'Đã bàn giao cho đơn vị vận chuyển', '2026-05-22T11:05:48'),
(392, 101, 'DangGiao', 'DaGiao', 5, N'Giao hàng thành công', '2026-05-23T20:05:48'),
(393, 102, NULL, 'ChoXacNhan', 41, N'Khách hàng đặt hàng', '2026-05-22T20:06:55'),
(394, 102, 'ChoXacNhan', 'DaXacNhan', 4, N'Đã gọi điện xác nhận với khách', '2026-05-22T21:24:55'),
(395, 102, 'DaXacNhan', 'DangGiao', 5, N'Đã bàn giao cho đơn vị vận chuyển', '2026-05-23T14:24:55'),
(396, 102, 'DangGiao', 'DaGiao', 5, N'Giao hàng thành công', '2026-05-24T06:24:55'),
(397, 103, NULL, 'ChoXacNhan', 17, N'Khách hàng đặt hàng', '2026-05-23T12:27:18'),
(398, 103, 'ChoXacNhan', 'DaXacNhan', 5, N'Đã gọi điện xác nhận với khách', '2026-05-23T16:45:18'),
(399, 103, 'DaXacNhan', 'DangGiao', 3, N'Đã bàn giao cho đơn vị vận chuyển', '2026-05-24T04:45:18'),
(400, 103, 'DangGiao', 'DaGiao', 3, N'Giao hàng thành công', '2026-05-25T04:45:18');
INSERT INTO LichSuDonHang (MaLichSu, MaDonHang, TrangThaiCu, TrangThaiMoi, MaTaiKhoan, GhiChu, ThoiGian) VALUES
(401, 104, NULL, 'ChoXacNhan', 20, N'Khách hàng đặt hàng', '2026-05-27T11:38:24'),
(402, 104, 'ChoXacNhan', 'DaHuy', 6, N'Khách yêu cầu hủy qua tổng đài', '2026-05-27T16:06:24'),
(403, 105, NULL, 'ChoXacNhan', 11, N'Khách hàng đặt hàng', '2026-05-30T12:43:40'),
(404, 105, 'ChoXacNhan', 'DaXacNhan', 5, N'Đã gọi điện xác nhận với khách', '2026-05-30T16:49:40'),
(405, 105, 'DaXacNhan', 'DangGiao', 3, N'Đã bàn giao cho đơn vị vận chuyển', '2026-05-31T22:49:40'),
(406, 105, 'DangGiao', 'DaGiao', 3, N'Giao hàng thành công', '2026-06-02T07:49:40'),
(407, 106, NULL, 'ChoXacNhan', 31, N'Khách hàng đặt hàng', '2026-05-31T20:53:11'),
(408, 106, 'ChoXacNhan', 'DaXacNhan', 5, N'Đã gọi điện xác nhận với khách', '2026-06-01T01:39:11'),
(409, 106, 'DaXacNhan', 'DangGiao', 5, N'Đã bàn giao cho đơn vị vận chuyển', '2026-06-01T10:39:11'),
(410, 106, 'DangGiao', 'DaGiao', 5, N'Giao hàng thành công', '2026-06-03T06:39:11'),
(411, 107, NULL, 'ChoXacNhan', 35, N'Khách hàng đặt hàng', '2026-06-01T22:39:36'),
(412, 107, 'ChoXacNhan', 'DaXacNhan', 6, N'Đã gọi điện xác nhận với khách', '2026-06-01T23:44:36'),
(413, 107, 'DaXacNhan', 'DangGiao', 5, N'Đã bàn giao cho đơn vị vận chuyển', '2026-06-03T00:44:36'),
(414, 107, 'DangGiao', 'DaHuy', 4, N'Khách hàng không nghe máy sau 3 lần liên hệ xác nhận', '2026-06-03T07:29:36'),
(415, 108, NULL, 'ChoXacNhan', 42, N'Khách hàng đặt hàng', '2026-06-06T15:22:41'),
(416, 108, 'ChoXacNhan', 'DaXacNhan', 4, N'Đã gọi điện xác nhận với khách', '2026-06-06T16:16:41'),
(417, 108, 'DaXacNhan', 'DangGiao', 5, N'Đã bàn giao cho đơn vị vận chuyển', '2026-06-07T06:16:41'),
(418, 108, 'DangGiao', 'DaGiao', 5, N'Giao hàng thành công', '2026-06-09T04:16:41'),
(419, 109, NULL, 'ChoXacNhan', 16, N'Khách hàng đặt hàng', '2026-06-07T12:31:55'),
(420, 109, 'ChoXacNhan', 'DaXacNhan', 3, N'Đã gọi điện xác nhận với khách', '2026-06-07T15:33:55'),
(421, 109, 'DaXacNhan', 'DangGiao', 6, N'Đã bàn giao cho đơn vị vận chuyển', '2026-06-08T01:33:55'),
(422, 109, 'DangGiao', 'DaGiao', 6, N'Giao hàng thành công', '2026-06-08T13:33:55'),
(423, 110, NULL, 'ChoXacNhan', 32, N'Khách hàng đặt hàng', '2026-06-07T15:03:33'),
(424, 110, 'ChoXacNhan', 'DaXacNhan', 4, N'Đã gọi điện xác nhận với khách', '2026-06-07T16:04:33'),
(425, 110, 'DaXacNhan', 'DangGiao', 3, N'Đã bàn giao cho đơn vị vận chuyển', '2026-06-08T20:04:33'),
(426, 110, 'DangGiao', 'DaGiao', 3, N'Giao hàng thành công', '2026-06-11T13:04:33'),
(427, 111, NULL, 'ChoXacNhan', 38, N'Khách hàng đặt hàng', '2026-06-07T19:53:49'),
(428, 111, 'ChoXacNhan', 'DaXacNhan', 4, N'Đã gọi điện xác nhận với khách', '2026-06-07T21:17:49'),
(429, 111, 'DaXacNhan', 'DangGiao', 5, N'Đã bàn giao cho đơn vị vận chuyển', '2026-06-08T18:17:49'),
(430, 111, 'DangGiao', 'DaGiao', 5, N'Giao hàng thành công', '2026-06-10T19:17:49'),
(431, 112, NULL, 'ChoXacNhan', 13, N'Khách hàng đặt hàng', '2026-06-07T20:08:18'),
(432, 112, 'ChoXacNhan', 'DaXacNhan', 3, N'Đã gọi điện xác nhận với khách', '2026-06-07T21:47:18'),
(433, 112, 'DaXacNhan', 'DangGiao', 4, N'Đã bàn giao cho đơn vị vận chuyển', '2026-06-08T10:47:18'),
(434, 112, 'DangGiao', 'DaGiao', 4, N'Giao hàng thành công', '2026-06-09T15:47:18'),
(435, 113, NULL, 'ChoXacNhan', 20, N'Khách hàng đặt hàng', '2026-06-08T08:15:46'),
(436, 113, 'ChoXacNhan', 'DaXacNhan', 4, N'Đã gọi điện xác nhận với khách', '2026-06-08T11:38:46'),
(437, 113, 'DaXacNhan', 'DangGiao', 5, N'Đã bàn giao cho đơn vị vận chuyển', '2026-06-08T18:38:46'),
(438, 113, 'DangGiao', 'DaGiao', 5, N'Giao hàng thành công', '2026-06-09T22:38:46'),
(439, 114, NULL, 'ChoXacNhan', 46, N'Khách hàng đặt hàng', '2026-06-08T19:46:44'),
(440, 114, 'ChoXacNhan', 'DaXacNhan', 5, N'Đã gọi điện xác nhận với khách', '2026-06-08T22:14:44');
INSERT INTO LichSuDonHang (MaLichSu, MaDonHang, TrangThaiCu, TrangThaiMoi, MaTaiKhoan, GhiChu, ThoiGian) VALUES
(441, 114, 'DaXacNhan', 'DangGiao', 4, N'Đã bàn giao cho đơn vị vận chuyển', '2026-06-09T12:14:44'),
(442, 114, 'DangGiao', 'DaGiao', 4, N'Giao hàng thành công', '2026-06-11T03:14:44'),
(443, 115, NULL, 'ChoXacNhan', 49, N'Khách hàng đặt hàng', '2026-06-10T14:40:13'),
(444, 115, 'ChoXacNhan', 'DaXacNhan', 4, N'Đã gọi điện xác nhận với khách', '2026-06-10T19:13:13'),
(445, 115, 'DaXacNhan', 'DangGiao', 4, N'Đã bàn giao cho đơn vị vận chuyển', '2026-06-11T06:13:13'),
(446, 115, 'DangGiao', 'DaGiao', 4, N'Giao hàng thành công', '2026-06-12T13:13:13'),
(447, 116, NULL, 'ChoXacNhan', 25, N'Khách hàng đặt hàng', '2026-06-13T13:04:40'),
(448, 116, 'ChoXacNhan', 'DaXacNhan', 6, N'Đã gọi điện xác nhận với khách', '2026-06-13T14:07:40'),
(449, 116, 'DaXacNhan', 'DaHuy', 3, N'Khách yêu cầu hủy qua tổng đài', '2026-06-13T18:30:40'),
(450, 117, NULL, 'ChoXacNhan', 48, N'Khách hàng đặt hàng', '2026-06-14T20:00:38'),
(451, 117, 'ChoXacNhan', 'DaXacNhan', 5, N'Đã gọi điện xác nhận với khách', '2026-06-14T23:51:38'),
(452, 117, 'DaXacNhan', 'DaHuy', 6, N'Giao hàng không thành công 3 lần', '2026-06-15T00:29:38'),
(453, 118, NULL, 'ChoXacNhan', 46, N'Khách hàng đặt hàng', '2026-06-17T13:31:29'),
(454, 118, 'ChoXacNhan', 'DaXacNhan', 5, N'Đã gọi điện xác nhận với khách', '2026-06-17T18:19:29'),
(455, 118, 'DaXacNhan', 'DangGiao', 5, N'Đã bàn giao cho đơn vị vận chuyển', '2026-06-18T09:19:29'),
(456, 118, 'DangGiao', 'DaGiao', 5, N'Giao hàng thành công', '2026-06-21T01:19:29'),
(457, 119, NULL, 'ChoXacNhan', 40, N'Khách hàng đặt hàng', '2026-06-20T14:24:47'),
(458, 119, 'ChoXacNhan', 'DaXacNhan', 3, N'Đã gọi điện xác nhận với khách', '2026-06-20T15:39:47'),
(459, 119, 'DaXacNhan', 'DangGiao', 5, N'Đã bàn giao cho đơn vị vận chuyển', '2026-06-21T07:39:47'),
(460, 119, 'DangGiao', 'DaGiao', 5, N'Giao hàng thành công', '2026-06-21T17:39:47'),
(461, 120, NULL, 'ChoXacNhan', 22, N'Khách hàng đặt hàng', '2026-06-20T22:45:07'),
(462, 120, 'ChoXacNhan', 'DaXacNhan', 6, N'Đã gọi điện xác nhận với khách', '2026-06-21T03:32:07'),
(463, 120, 'DaXacNhan', 'DangGiao', 4, N'Đã bàn giao cho đơn vị vận chuyển', '2026-06-21T10:32:07'),
(464, 120, 'DangGiao', 'DaGiao', 4, N'Giao hàng thành công', '2026-06-23T09:32:07'),
(465, 121, NULL, 'ChoXacNhan', 26, N'Khách hàng đặt hàng', '2026-06-21T13:35:11'),
(466, 121, 'ChoXacNhan', 'DaXacNhan', 5, N'Đã gọi điện xác nhận với khách', '2026-06-21T15:44:11'),
(467, 121, 'DaXacNhan', 'DangGiao', 6, N'Đã bàn giao cho đơn vị vận chuyển', '2026-06-22T10:44:11'),
(468, 121, 'DangGiao', 'DaGiao', 6, N'Giao hàng thành công', '2026-06-25T08:44:11'),
(469, 122, NULL, 'ChoXacNhan', 37, N'Khách hàng đặt hàng', '2026-06-22T13:55:10'),
(470, 122, 'ChoXacNhan', 'DaXacNhan', 5, N'Đã gọi điện xác nhận với khách', '2026-06-22T17:22:10'),
(471, 122, 'DaXacNhan', 'DangGiao', 6, N'Đã bàn giao cho đơn vị vận chuyển', '2026-06-23T05:22:10'),
(472, 122, 'DangGiao', 'DaGiao', 6, N'Giao hàng thành công', '2026-06-24T06:22:10'),
(473, 123, NULL, 'ChoXacNhan', 22, N'Khách hàng đặt hàng', '2026-06-22T13:59:59'),
(474, 123, 'ChoXacNhan', 'DaXacNhan', 4, N'Đã gọi điện xác nhận với khách', '2026-06-22T18:35:59'),
(475, 123, 'DaXacNhan', 'DangGiao', 4, N'Đã bàn giao cho đơn vị vận chuyển', '2026-06-23T20:35:59'),
(476, 123, 'DangGiao', 'DaGiao', 4, N'Giao hàng thành công', '2026-06-25T10:35:59'),
(477, 124, NULL, 'ChoXacNhan', 23, N'Khách hàng đặt hàng', '2026-06-25T13:21:42'),
(478, 124, 'ChoXacNhan', 'DaXacNhan', 6, N'Đã gọi điện xác nhận với khách', '2026-06-25T17:18:42'),
(479, 124, 'DaXacNhan', 'DangGiao', 6, N'Đã bàn giao cho đơn vị vận chuyển', '2026-06-26T21:18:42'),
(480, 124, 'DangGiao', 'DaGiao', 6, N'Giao hàng thành công', '2026-06-28T03:18:42');
INSERT INTO LichSuDonHang (MaLichSu, MaDonHang, TrangThaiCu, TrangThaiMoi, MaTaiKhoan, GhiChu, ThoiGian) VALUES
(481, 125, NULL, 'ChoXacNhan', 37, N'Khách hàng đặt hàng', '2026-06-30T10:23:03'),
(482, 125, 'ChoXacNhan', 'DaXacNhan', 5, N'Đã gọi điện xác nhận với khách', '2026-06-30T13:39:03'),
(483, 125, 'DaXacNhan', 'DangGiao', 4, N'Đã bàn giao cho đơn vị vận chuyển', '2026-07-01T17:39:03'),
(484, 125, 'DangGiao', 'DaGiao', 4, N'Giao hàng thành công', '2026-07-04T08:39:03'),
(485, 126, NULL, 'ChoXacNhan', 49, N'Khách hàng đặt hàng', '2026-07-07T11:56:40'),
(486, 126, 'ChoXacNhan', 'DaXacNhan', 6, N'Đã gọi điện xác nhận với khách', '2026-07-07T14:06:40'),
(487, 126, 'DaXacNhan', 'DangGiao', 3, N'Đã bàn giao cho đơn vị vận chuyển', '2026-07-08T05:06:40'),
(488, 126, 'DangGiao', 'DaGiao', 3, N'Giao hàng thành công', '2026-07-10T20:06:40'),
(489, 127, NULL, 'ChoXacNhan', 42, N'Khách hàng đặt hàng', '2026-07-13T08:13:58'),
(490, 127, 'ChoXacNhan', 'DaXacNhan', 6, N'Đã gọi điện xác nhận với khách', '2026-07-13T12:26:58'),
(491, 127, 'DaXacNhan', 'DangGiao', 3, N'Đã bàn giao cho đơn vị vận chuyển', '2026-07-14T17:26:58'),
(492, 127, 'DangGiao', 'DaGiao', 3, N'Giao hàng thành công', '2026-07-16T07:26:58'),
(493, 128, NULL, 'ChoXacNhan', 44, N'Khách hàng đặt hàng', '2026-07-15T22:26:23'),
(494, 128, 'ChoXacNhan', 'DaXacNhan', 5, N'Đã gọi điện xác nhận với khách', '2026-07-16T02:23:23'),
(495, 128, 'DaXacNhan', 'DangGiao', 4, N'Đã bàn giao cho đơn vị vận chuyển', '2026-07-17T06:23:23'),
(496, 128, 'DangGiao', 'DaGiao', 4, N'Giao hàng thành công', '2026-07-19T17:23:23'),
(497, 129, NULL, 'ChoXacNhan', 37, N'Khách hàng đặt hàng', '2026-07-16T21:21:16'),
(498, 129, 'ChoXacNhan', 'DaXacNhan', 4, N'Đã gọi điện xác nhận với khách', '2026-07-17T01:00:16'),
(499, 129, 'DaXacNhan', 'DangGiao', 4, N'Đã bàn giao cho đơn vị vận chuyển', '2026-07-18T06:00:16'),
(500, 129, 'DangGiao', 'DaGiao', 4, N'Giao hàng thành công', '2026-07-19T17:00:16'),
(501, 130, NULL, 'ChoXacNhan', 29, N'Khách hàng đặt hàng', '2026-07-17T15:55:23'),
(502, 130, 'ChoXacNhan', 'DaXacNhan', 6, N'Đã gọi điện xác nhận với khách', '2026-07-17T18:56:23'),
(503, 130, 'DaXacNhan', 'DangGiao', 5, N'Đã bàn giao cho đơn vị vận chuyển', '2026-07-18T13:56:23'),
(504, 130, 'DangGiao', 'DaGiao', 5, N'Giao hàng thành công', '2026-07-19T00:56:23'),
(505, 131, NULL, 'ChoXacNhan', 38, N'Khách hàng đặt hàng', '2026-07-19T14:46:54'),
(506, 131, 'ChoXacNhan', 'DaXacNhan', 6, N'Đã gọi điện xác nhận với khách', '2026-07-19T19:28:54'),
(507, 131, 'DaXacNhan', 'DangGiao', 4, N'Đã bàn giao cho đơn vị vận chuyển', '2026-07-20T17:28:54'),
(508, 131, 'DangGiao', 'DaGiao', 4, N'Giao hàng thành công', '2026-07-23T09:28:54'),
(509, 132, NULL, 'ChoXacNhan', 17, N'Khách hàng đặt hàng', '2026-07-20T10:48:54'),
(510, 132, 'ChoXacNhan', 'DaXacNhan', 3, N'Đã gọi điện xác nhận với khách', '2026-07-20T14:05:54'),
(511, 132, 'DaXacNhan', 'DangGiao', 3, N'Đã bàn giao cho đơn vị vận chuyển', '2026-07-20T21:05:54'),
(512, 132, 'DangGiao', 'DaGiao', 3, N'Giao hàng thành công', '2026-07-22T14:05:54'),
(513, 133, NULL, 'ChoXacNhan', 49, N'Khách hàng đặt hàng', '2026-07-20T14:47:13'),
(514, 133, 'ChoXacNhan', 'DaXacNhan', 4, N'Đã gọi điện xác nhận với khách', '2026-07-20T15:30:13'),
(515, 133, 'DaXacNhan', 'DangGiao', 4, N'Đã bàn giao cho đơn vị vận chuyển', '2026-07-21T09:30:13'),
(516, 133, 'DangGiao', 'DaGiao', 4, N'Giao hàng thành công', '2026-07-23T02:30:13'),
(517, 134, NULL, 'ChoXacNhan', 35, N'Khách hàng đặt hàng', '2026-07-21T10:54:24'),
(518, 134, 'ChoXacNhan', 'DaXacNhan', 3, N'Đã gọi điện xác nhận với khách', '2026-07-21T13:36:24'),
(519, 134, 'DaXacNhan', 'DangGiao', 3, N'Đã bàn giao cho đơn vị vận chuyển', '2026-07-21T22:36:24'),
(520, 134, 'DangGiao', 'DaGiao', 3, N'Giao hàng thành công', '2026-07-24T14:36:24');
INSERT INTO LichSuDonHang (MaLichSu, MaDonHang, TrangThaiCu, TrangThaiMoi, MaTaiKhoan, GhiChu, ThoiGian) VALUES
(521, 135, NULL, 'ChoXacNhan', 41, N'Khách hàng đặt hàng', '2026-07-22T12:01:00'),
(522, 135, 'ChoXacNhan', 'DaXacNhan', 6, N'Đã gọi điện xác nhận với khách', '2026-07-22T14:16:00'),
(523, 135, 'DaXacNhan', 'DangGiao', 6, N'Đã bàn giao cho đơn vị vận chuyển', '2026-07-23T07:16:00'),
(524, 135, 'DangGiao', 'DaGiao', 6, N'Giao hàng thành công', '2026-07-24T10:16:00'),
(525, 136, NULL, 'ChoXacNhan', 8, N'Khách hàng đặt hàng', '2026-07-24T15:53:30'),
(526, 136, 'ChoXacNhan', 'DaXacNhan', 5, N'Đã gọi điện xác nhận với khách', '2026-07-24T17:49:30'),
(527, 136, 'DaXacNhan', 'DangGiao', 5, N'Đã bàn giao cho đơn vị vận chuyển', '2026-07-25T18:49:30'),
(528, 136, 'DangGiao', 'DaGiao', 5, N'Giao hàng thành công', '2026-07-27T22:49:30'),
(529, 137, NULL, 'ChoXacNhan', 36, N'Khách hàng đặt hàng', '2026-07-24T20:49:47'),
(530, 137, 'ChoXacNhan', 'DaXacNhan', 4, N'Đã gọi điện xác nhận với khách', '2026-07-25T00:12:47'),
(531, 137, 'DaXacNhan', 'DangGiao', 5, N'Đã bàn giao cho đơn vị vận chuyển', '2026-07-26T00:12:47'),
(532, 137, 'DangGiao', 'DaGiao', 5, N'Giao hàng thành công', '2026-07-28T07:12:47'),
(533, 138, NULL, 'ChoXacNhan', 35, N'Khách hàng đặt hàng', '2026-07-25T13:56:16'),
(534, 138, 'ChoXacNhan', 'DaXacNhan', 5, N'Đã gọi điện xác nhận với khách', '2026-07-25T17:25:16'),
(535, 138, 'DaXacNhan', 'DangGiao', 4, N'Đã bàn giao cho đơn vị vận chuyển', '2026-07-25T23:25:16'),
(536, 138, 'DangGiao', 'DaGiao', 4, N'Giao hàng thành công', '2026-07-28T14:25:16'),
(537, 139, NULL, 'ChoXacNhan', 14, N'Khách hàng đặt hàng', '2026-07-26T14:53:50'),
(538, 139, 'ChoXacNhan', 'DaXacNhan', 3, N'Đã gọi điện xác nhận với khách', '2026-07-26T16:27:50'),
(539, 139, 'DaXacNhan', 'DangGiao', 4, N'Đã bàn giao cho đơn vị vận chuyển', '2026-07-27T01:27:50'),
(540, 139, 'DangGiao', 'DaGiao', 4, N'Giao hàng thành công', '2026-07-28T08:27:50'),
(541, 140, NULL, 'ChoXacNhan', 26, N'Khách hàng đặt hàng', '2026-07-31T13:59:20'),
(542, 140, 'ChoXacNhan', 'DaXacNhan', 4, N'Đã gọi điện xác nhận với khách', '2026-07-31T18:11:20'),
(543, 140, 'DaXacNhan', 'DangGiao', 3, N'Đã bàn giao cho đơn vị vận chuyển', '2026-08-01T10:11:20'),
(544, 140, 'DangGiao', 'DaGiao', 3, N'Giao hàng thành công', '2026-08-03T19:11:20'),
(545, 141, NULL, 'ChoXacNhan', 46, N'Khách hàng đặt hàng', '2026-08-01T21:30:52'),
(546, 141, 'ChoXacNhan', 'DaXacNhan', 5, N'Đã gọi điện xác nhận với khách', '2026-08-02T02:03:52'),
(547, 141, 'DaXacNhan', 'DangGiao', 4, N'Đã bàn giao cho đơn vị vận chuyển', '2026-08-03T08:03:52'),
(548, 141, 'DangGiao', 'DaGiao', 4, N'Giao hàng thành công', '2026-08-05T09:03:52'),
(549, 142, NULL, 'ChoXacNhan', 51, N'Khách hàng đặt hàng', '2026-08-03T09:16:27'),
(550, 142, 'ChoXacNhan', 'DaXacNhan', 4, N'Đã gọi điện xác nhận với khách', '2026-08-03T13:16:27'),
(551, 142, 'DaXacNhan', 'DangGiao', 5, N'Đã bàn giao cho đơn vị vận chuyển', '2026-08-04T00:16:27'),
(552, 142, 'DangGiao', 'DaGiao', 5, N'Giao hàng thành công', '2026-08-07T00:16:27'),
(553, 143, NULL, 'ChoXacNhan', 41, N'Khách hàng đặt hàng', '2026-08-07T13:57:07'),
(554, 143, 'ChoXacNhan', 'DaHuy', 41, N'Tôi muốn đổi sang sản phẩm khác', '2026-08-07T16:41:07'),
(555, 144, NULL, 'ChoXacNhan', 18, N'Khách hàng đặt hàng', '2026-08-09T20:05:51'),
(556, 144, 'ChoXacNhan', 'DaXacNhan', 3, N'Đã gọi điện xác nhận với khách', '2026-08-09T21:23:51'),
(557, 144, 'DaXacNhan', 'DangGiao', 6, N'Đã bàn giao cho đơn vị vận chuyển', '2026-08-10T02:23:51'),
(558, 144, 'DangGiao', 'DaGiao', 6, N'Giao hàng thành công', '2026-08-11T02:23:51'),
(559, 145, NULL, 'ChoXacNhan', 35, N'Khách hàng đặt hàng', '2026-08-17T10:43:21'),
(560, 145, 'ChoXacNhan', 'DaXacNhan', 5, N'Đã gọi điện xác nhận với khách', '2026-08-17T13:54:21');
INSERT INTO LichSuDonHang (MaLichSu, MaDonHang, TrangThaiCu, TrangThaiMoi, MaTaiKhoan, GhiChu, ThoiGian) VALUES
(561, 145, 'DaXacNhan', 'DangGiao', 5, N'Đã bàn giao cho đơn vị vận chuyển', '2026-08-18T02:54:21'),
(562, 145, 'DangGiao', 'DaGiao', 5, N'Giao hàng thành công', '2026-08-19T03:54:21'),
(563, 146, NULL, 'ChoXacNhan', 37, N'Khách hàng đặt hàng', '2026-08-18T10:29:56'),
(564, 146, 'ChoXacNhan', 'DaXacNhan', 3, N'Đã gọi điện xác nhận với khách', '2026-08-18T15:08:56'),
(565, 146, 'DaXacNhan', 'DangGiao', 4, N'Đã bàn giao cho đơn vị vận chuyển', '2026-08-19T01:08:56'),
(566, 146, 'DangGiao', 'DaGiao', 4, N'Giao hàng thành công', '2026-08-20T01:08:56'),
(567, 147, NULL, 'ChoXacNhan', 26, N'Khách hàng đặt hàng', '2026-08-18T13:57:16'),
(568, 147, 'ChoXacNhan', 'DaXacNhan', 3, N'Đã gọi điện xác nhận với khách', '2026-08-18T14:23:16'),
(569, 147, 'DaXacNhan', 'DangGiao', 3, N'Đã bàn giao cho đơn vị vận chuyển', '2026-08-19T18:23:16'),
(570, 147, 'DangGiao', 'DaGiao', 3, N'Giao hàng thành công', '2026-08-21T18:23:16'),
(571, 148, NULL, 'ChoXacNhan', 38, N'Khách hàng đặt hàng', '2026-08-24T22:44:22'),
(572, 148, 'ChoXacNhan', 'DaXacNhan', 3, N'Đã gọi điện xác nhận với khách', '2026-08-25T01:17:22'),
(573, 148, 'DaXacNhan', 'DangGiao', 5, N'Đã bàn giao cho đơn vị vận chuyển', '2026-08-26T04:17:22'),
(574, 148, 'DangGiao', 'DaGiao', 5, N'Giao hàng thành công', '2026-08-26T16:17:22'),
(575, 149, NULL, 'ChoXacNhan', 37, N'Khách hàng đặt hàng', '2026-08-25T10:33:23'),
(576, 149, 'ChoXacNhan', 'DaXacNhan', 6, N'Đã gọi điện xác nhận với khách', '2026-08-25T12:50:23'),
(577, 149, 'DaXacNhan', 'DaHuy', 5, N'Khách từ chối nhận hàng khi giao', '2026-08-25T14:21:23'),
(578, 150, NULL, 'ChoXacNhan', 55, N'Khách hàng đặt hàng', '2026-08-25T11:54:25'),
(579, 150, 'ChoXacNhan', 'DaXacNhan', 3, N'Đã gọi điện xác nhận với khách', '2026-08-25T15:46:25'),
(580, 150, 'DaXacNhan', 'DangGiao', 4, N'Đã bàn giao cho đơn vị vận chuyển', '2026-08-25T21:46:25'),
(581, 150, 'DangGiao', 'DaGiao', 4, N'Giao hàng thành công', '2026-08-27T09:46:25'),
(582, 151, NULL, 'ChoXacNhan', 54, N'Khách hàng đặt hàng', '2026-08-31T12:16:09'),
(583, 151, 'ChoXacNhan', 'DaXacNhan', 4, N'Đã gọi điện xác nhận với khách', '2026-08-31T16:59:09'),
(584, 151, 'DaXacNhan', 'DangGiao', 4, N'Đã bàn giao cho đơn vị vận chuyển', '2026-09-01T05:59:09'),
(585, 151, 'DangGiao', 'DaGiao', 4, N'Giao hàng thành công', '2026-09-01T15:59:09'),
(586, 152, NULL, 'ChoXacNhan', 14, N'Khách hàng đặt hàng', '2026-08-31T19:38:53'),
(587, 152, 'ChoXacNhan', 'DaXacNhan', 3, N'Đã gọi điện xác nhận với khách', '2026-08-31T22:43:53'),
(588, 152, 'DaXacNhan', 'DangGiao', 6, N'Đã bàn giao cho đơn vị vận chuyển', '2026-09-01T21:43:53'),
(589, 152, 'DangGiao', 'DaGiao', 6, N'Giao hàng thành công', '2026-09-02T12:43:53'),
(590, 153, NULL, 'ChoXacNhan', 16, N'Khách hàng đặt hàng', '2026-09-03T12:02:55'),
(591, 153, 'ChoXacNhan', 'DaXacNhan', 3, N'Đã gọi điện xác nhận với khách', '2026-09-03T14:08:55'),
(592, 153, 'DaXacNhan', 'DangGiao', 6, N'Đã bàn giao cho đơn vị vận chuyển', '2026-09-04T14:08:55'),
(593, 153, 'DangGiao', 'DaGiao', 6, N'Giao hàng thành công', '2026-09-05T18:08:55'),
(594, 154, NULL, 'ChoXacNhan', 44, N'Khách hàng đặt hàng', '2026-09-05T20:35:17'),
(595, 154, 'ChoXacNhan', 'DaXacNhan', 4, N'Đã gọi điện xác nhận với khách', '2026-09-05T20:57:17'),
(596, 154, 'DaXacNhan', 'DangGiao', 6, N'Đã bàn giao cho đơn vị vận chuyển', '2026-09-06T01:57:17'),
(597, 154, 'DangGiao', 'DaGiao', 6, N'Giao hàng thành công', '2026-09-07T05:57:17'),
(598, 155, NULL, 'ChoXacNhan', 38, N'Khách hàng đặt hàng', '2026-09-07T10:17:06'),
(599, 155, 'ChoXacNhan', 'DaXacNhan', 6, N'Đã gọi điện xác nhận với khách', '2026-09-07T15:07:06'),
(600, 155, 'DaXacNhan', 'DangGiao', 3, N'Đã bàn giao cho đơn vị vận chuyển', '2026-09-08T18:07:06');
INSERT INTO LichSuDonHang (MaLichSu, MaDonHang, TrangThaiCu, TrangThaiMoi, MaTaiKhoan, GhiChu, ThoiGian) VALUES
(601, 155, 'DangGiao', 'DaGiao', 3, N'Giao hàng thành công', '2026-09-09T05:07:06'),
(602, 156, NULL, 'ChoXacNhan', 13, N'Khách hàng đặt hàng', '2026-09-07T15:59:41'),
(603, 156, 'ChoXacNhan', 'DaXacNhan', 5, N'Đã gọi điện xác nhận với khách', '2026-09-07T18:56:41'),
(604, 156, 'DaXacNhan', 'DangGiao', 6, N'Đã bàn giao cho đơn vị vận chuyển', '2026-09-08T10:56:41'),
(605, 156, 'DangGiao', 'DaGiao', 6, N'Giao hàng thành công', '2026-09-09T04:56:41'),
(606, 157, NULL, 'ChoXacNhan', 30, N'Khách hàng đặt hàng', '2026-09-07T19:09:18'),
(607, 157, 'ChoXacNhan', 'DaXacNhan', 6, N'Đã gọi điện xác nhận với khách', '2026-09-07T19:56:18'),
(608, 157, 'DaXacNhan', 'DangGiao', 5, N'Đã bàn giao cho đơn vị vận chuyển', '2026-09-08T16:56:18'),
(609, 157, 'DangGiao', 'DaGiao', 5, N'Giao hàng thành công', '2026-09-10T01:56:18'),
(610, 158, NULL, 'ChoXacNhan', 55, N'Khách hàng đặt hàng', '2026-09-08T21:48:58'),
(611, 158, 'ChoXacNhan', 'DaXacNhan', 5, N'Đã gọi điện xác nhận với khách', '2026-09-09T02:27:58'),
(612, 158, 'DaXacNhan', 'DangGiao', 4, N'Đã bàn giao cho đơn vị vận chuyển', '2026-09-10T00:27:58'),
(613, 158, 'DangGiao', 'DaGiao', 4, N'Giao hàng thành công', '2026-09-11T09:27:58'),
(614, 159, NULL, 'ChoXacNhan', 41, N'Khách hàng đặt hàng', '2026-09-08T22:08:30'),
(615, 159, 'ChoXacNhan', 'DaXacNhan', 5, N'Đã gọi điện xác nhận với khách', '2026-09-09T02:24:30'),
(616, 159, 'DaXacNhan', 'DangGiao', 5, N'Đã bàn giao cho đơn vị vận chuyển', '2026-09-09T15:24:30'),
(617, 159, 'DangGiao', 'DaGiao', 5, N'Giao hàng thành công', '2026-09-12T05:24:30'),
(618, 160, NULL, 'ChoXacNhan', 21, N'Khách hàng đặt hàng', '2026-09-12T11:20:34'),
(619, 160, 'ChoXacNhan', 'DaXacNhan', 3, N'Đã gọi điện xác nhận với khách', '2026-09-12T15:18:34'),
(620, 160, 'DaXacNhan', 'DangGiao', 5, N'Đã bàn giao cho đơn vị vận chuyển', '2026-09-13T10:18:34'),
(621, 160, 'DangGiao', 'DaGiao', 5, N'Giao hàng thành công', '2026-09-14T00:18:34'),
(622, 161, NULL, 'ChoXacNhan', 19, N'Khách hàng đặt hàng', '2026-09-24T09:06:32'),
(623, 161, 'ChoXacNhan', 'DaXacNhan', 6, N'Đã gọi điện xác nhận với khách', '2026-09-24T10:09:32'),
(624, 161, 'DaXacNhan', 'DangGiao', 3, N'Đã bàn giao cho đơn vị vận chuyển', '2026-09-25T15:09:32'),
(625, 161, 'DangGiao', 'DaGiao', 3, N'Giao hàng thành công', '2026-09-26T06:09:32'),
(626, 162, NULL, 'ChoXacNhan', 39, N'Khách hàng đặt hàng', '2026-09-25T11:14:49'),
(627, 162, 'ChoXacNhan', 'DaXacNhan', 5, N'Đã gọi điện xác nhận với khách', '2026-09-25T13:28:49'),
(628, 162, 'DaXacNhan', 'DaHuy', 4, N'Khách yêu cầu hủy qua tổng đài', '2026-09-25T20:03:49'),
(629, 163, NULL, 'ChoXacNhan', 10, N'Khách hàng đặt hàng', '2026-09-25T21:31:52'),
(630, 163, 'ChoXacNhan', 'DaHuy', 3, N'Khách từ chối nhận hàng khi giao', '2026-09-26T07:27:52'),
(631, 164, NULL, 'ChoXacNhan', 22, N'Khách hàng đặt hàng', '2026-09-27T21:45:21'),
(632, 164, 'ChoXacNhan', 'DaXacNhan', 3, N'Đã gọi điện xác nhận với khách', '2026-09-28T01:48:21'),
(633, 164, 'DaXacNhan', 'DangGiao', 5, N'Đã bàn giao cho đơn vị vận chuyển', '2026-09-29T04:48:21'),
(634, 164, 'DangGiao', 'DaGiao', 5, N'Giao hàng thành công', '2026-10-01T00:48:21'),
(635, 165, NULL, 'ChoXacNhan', 8, N'Khách hàng đặt hàng', '2026-09-28T22:24:52'),
(636, 165, 'ChoXacNhan', 'DaXacNhan', 6, N'Đã gọi điện xác nhận với khách', '2026-09-29T01:38:52'),
(637, 165, 'DaXacNhan', 'DaHuy', 3, N'Khách yêu cầu hủy qua tổng đài', '2026-09-29T03:25:52'),
(638, 166, NULL, 'ChoXacNhan', 13, N'Khách hàng đặt hàng', '2026-10-03T12:33:59'),
(639, 166, 'ChoXacNhan', 'DaHuy', 13, N'Muốn thay đổi địa chỉ nhận hàng', '2026-10-03T13:20:59'),
(640, 167, NULL, 'ChoXacNhan', 55, N'Khách hàng đặt hàng', '2026-10-03T15:11:48');
INSERT INTO LichSuDonHang (MaLichSu, MaDonHang, TrangThaiCu, TrangThaiMoi, MaTaiKhoan, GhiChu, ThoiGian) VALUES
(641, 167, 'ChoXacNhan', 'DaXacNhan', 3, N'Đã gọi điện xác nhận với khách', '2026-10-03T15:44:48'),
(642, 167, 'DaXacNhan', 'DangGiao', 4, N'Đã bàn giao cho đơn vị vận chuyển', '2026-10-04T19:44:48'),
(643, 167, 'DangGiao', 'DaGiao', 4, N'Giao hàng thành công', '2026-10-05T20:44:48'),
(644, 168, NULL, 'ChoXacNhan', 15, N'Khách hàng đặt hàng', '2026-10-04T08:30:06'),
(645, 168, 'ChoXacNhan', 'DaXacNhan', 5, N'Đã gọi điện xác nhận với khách', '2026-10-04T09:54:06'),
(646, 168, 'DaXacNhan', 'DangGiao', 3, N'Đã bàn giao cho đơn vị vận chuyển', '2026-10-04T16:54:06'),
(647, 168, 'DangGiao', 'DaGiao', 3, N'Giao hàng thành công', '2026-10-05T04:54:06'),
(648, 169, NULL, 'ChoXacNhan', 7, N'Khách hàng đặt hàng', '2026-10-08T13:17:58'),
(649, 169, 'ChoXacNhan', 'DaXacNhan', 3, N'Đã gọi điện xác nhận với khách', '2026-10-08T14:47:58'),
(650, 169, 'DaXacNhan', 'DangGiao', 5, N'Đã bàn giao cho đơn vị vận chuyển', '2026-10-09T19:47:58'),
(651, 169, 'DangGiao', 'DaGiao', 5, N'Giao hàng thành công', '2026-10-10T07:47:58'),
(652, 170, NULL, 'ChoXacNhan', 26, N'Khách hàng đặt hàng', '2026-10-09T09:22:39'),
(653, 170, 'ChoXacNhan', 'DaXacNhan', 4, N'Đã gọi điện xác nhận với khách', '2026-10-09T11:34:39'),
(654, 170, 'DaXacNhan', 'DangGiao', 4, N'Đã bàn giao cho đơn vị vận chuyển', '2026-10-10T06:34:39'),
(655, 170, 'DangGiao', 'DaGiao', 4, N'Giao hàng thành công', '2026-10-12T00:34:39'),
(656, 171, NULL, 'ChoXacNhan', 46, N'Khách hàng đặt hàng', '2026-10-09T12:42:57'),
(657, 171, 'ChoXacNhan', 'DaXacNhan', 3, N'Đã gọi điện xác nhận với khách', '2026-10-09T16:47:57'),
(658, 171, 'DaXacNhan', 'DangGiao', 4, N'Đã bàn giao cho đơn vị vận chuyển', '2026-10-10T12:47:57'),
(659, 171, 'DangGiao', 'DaHuy', 3, N'Khách yêu cầu hủy qua tổng đài', '2026-10-10T15:32:57'),
(660, 172, NULL, 'ChoXacNhan', 53, N'Khách hàng đặt hàng', '2026-10-09T19:24:54'),
(661, 172, 'ChoXacNhan', 'DaXacNhan', 6, N'Đã gọi điện xác nhận với khách', '2026-10-09T23:12:54'),
(662, 172, 'DaXacNhan', 'DangGiao', 5, N'Đã bàn giao cho đơn vị vận chuyển', '2026-10-10T08:12:54'),
(663, 172, 'DangGiao', 'DaGiao', 5, N'Giao hàng thành công', '2026-10-11T05:12:54'),
(664, 173, NULL, 'ChoXacNhan', 53, N'Khách hàng đặt hàng', '2026-10-10T10:50:23'),
(665, 173, 'ChoXacNhan', 'DaXacNhan', 5, N'Đã gọi điện xác nhận với khách', '2026-10-10T13:17:23'),
(666, 173, 'DaXacNhan', 'DangGiao', 5, N'Đã bàn giao cho đơn vị vận chuyển', '2026-10-11T16:17:23'),
(667, 173, 'DangGiao', 'DaGiao', 5, N'Giao hàng thành công', '2026-10-13T20:17:23'),
(668, 174, NULL, 'ChoXacNhan', 41, N'Khách hàng đặt hàng', '2026-10-11T10:56:10'),
(669, 174, 'ChoXacNhan', 'DaHuy', 41, N'Không còn nhu cầu mua', '2026-10-11T17:34:10'),
(670, 175, NULL, 'ChoXacNhan', 48, N'Khách hàng đặt hàng', '2026-10-13T09:52:03'),
(671, 175, 'ChoXacNhan', 'DaXacNhan', 5, N'Đã gọi điện xác nhận với khách', '2026-10-13T12:16:03'),
(672, 175, 'DaXacNhan', 'DangGiao', 6, N'Đã bàn giao cho đơn vị vận chuyển', '2026-10-14T07:16:03'),
(673, 175, 'DangGiao', 'DaGiao', 6, N'Giao hàng thành công', '2026-10-14T20:16:03'),
(674, 176, NULL, 'ChoXacNhan', 40, N'Khách hàng đặt hàng', '2026-10-13T20:20:27'),
(675, 176, 'ChoXacNhan', 'DaXacNhan', 3, N'Đã gọi điện xác nhận với khách', '2026-10-13T23:32:27'),
(676, 176, 'DaXacNhan', 'DangGiao', 6, N'Đã bàn giao cho đơn vị vận chuyển', '2026-10-15T01:32:27'),
(677, 176, 'DangGiao', 'DaGiao', 6, N'Giao hàng thành công', '2026-10-15T16:32:27'),
(678, 177, NULL, 'ChoXacNhan', 37, N'Khách hàng đặt hàng', '2026-10-14T08:05:22'),
(679, 177, 'ChoXacNhan', 'DaXacNhan', 3, N'Đã gọi điện xác nhận với khách', '2026-10-14T10:48:22'),
(680, 177, 'DaXacNhan', 'DangGiao', 5, N'Đã bàn giao cho đơn vị vận chuyển', '2026-10-15T04:48:22');
INSERT INTO LichSuDonHang (MaLichSu, MaDonHang, TrangThaiCu, TrangThaiMoi, MaTaiKhoan, GhiChu, ThoiGian) VALUES
(681, 177, 'DangGiao', 'DaGiao', 5, N'Giao hàng thành công', '2026-10-16T19:48:22'),
(682, 178, NULL, 'ChoXacNhan', 61, N'Khách hàng đặt hàng', '2026-10-15T22:36:31'),
(683, 178, 'ChoXacNhan', 'DaXacNhan', 4, N'Đã gọi điện xác nhận với khách', '2026-10-15T23:31:31'),
(684, 178, 'DaXacNhan', 'DangGiao', 6, N'Đã bàn giao cho đơn vị vận chuyển', '2026-10-16T07:31:31'),
(685, 178, 'DangGiao', 'DaGiao', 6, N'Giao hàng thành công', '2026-10-18T11:31:31'),
(686, 179, NULL, 'ChoXacNhan', 44, N'Khách hàng đặt hàng', '2026-10-16T09:36:21'),
(687, 179, 'ChoXacNhan', 'DaXacNhan', 5, N'Đã gọi điện xác nhận với khách', '2026-10-16T13:15:21'),
(688, 179, 'DaXacNhan', 'DaHuy', 6, N'Khách yêu cầu hủy qua tổng đài', '2026-10-16T15:10:21'),
(689, 180, NULL, 'ChoXacNhan', 14, N'Khách hàng đặt hàng', '2026-10-16T12:11:14'),
(690, 180, 'ChoXacNhan', 'DaXacNhan', 6, N'Đã gọi điện xác nhận với khách', '2026-10-16T13:13:14'),
(691, 180, 'DaXacNhan', 'DangGiao', 6, N'Đã bàn giao cho đơn vị vận chuyển', '2026-10-17T15:13:14'),
(692, 180, 'DangGiao', 'DaHuy', 5, N'Khách yêu cầu hủy qua tổng đài', '2026-10-17T23:59:14'),
(693, 181, NULL, 'ChoXacNhan', 7, N'Khách hàng đặt hàng', '2026-10-16T22:25:19'),
(694, 181, 'ChoXacNhan', 'DaXacNhan', 4, N'Đã gọi điện xác nhận với khách', '2026-10-17T01:02:19'),
(695, 181, 'DaXacNhan', 'DangGiao', 6, N'Đã bàn giao cho đơn vị vận chuyển', '2026-10-17T14:02:19'),
(696, 181, 'DangGiao', 'DaGiao', 6, N'Giao hàng thành công', '2026-10-18T21:02:19'),
(697, 182, NULL, 'ChoXacNhan', 35, N'Khách hàng đặt hàng', '2026-10-17T19:03:16'),
(698, 183, NULL, 'ChoXacNhan', 11, N'Khách hàng đặt hàng', '2026-10-17T19:47:09'),
(699, 183, 'ChoXacNhan', 'DaXacNhan', 3, N'Đã gọi điện xác nhận với khách', '2026-10-18T13:12:51'),
(700, 184, NULL, 'ChoXacNhan', 25, N'Khách hàng đặt hàng', '2026-10-18T11:30:29'),
(701, 184, 'ChoXacNhan', 'DaXacNhan', 6, N'Đã gọi điện xác nhận với khách', '2026-10-19T01:00:21'),
(702, 184, 'DaXacNhan', 'DangGiao', 4, N'Đã bàn giao cho đơn vị vận chuyển', '2026-10-19T17:12:13'),
(703, 185, NULL, 'ChoXacNhan', 23, N'Khách hàng đặt hàng', '2026-10-18T11:50:49'),
(704, 186, NULL, 'ChoXacNhan', 46, N'Khách hàng đặt hàng', '2026-10-18T16:06:10'),
(705, 186, 'ChoXacNhan', 'DaXacNhan', 6, N'Đã gọi điện xác nhận với khách', '2026-10-19T04:27:07'),
(706, 187, NULL, 'ChoXacNhan', 59, N'Khách hàng đặt hàng', '2026-10-18T21:56:18'),
(707, 187, 'ChoXacNhan', 'DaXacNhan', 3, N'Đã gọi điện xác nhận với khách', '2026-10-19T08:49:43'),
(708, 187, 'DaXacNhan', 'DangGiao', 5, N'Đã bàn giao cho đơn vị vận chuyển', '2026-10-19T21:53:50'),
(709, 188, NULL, 'ChoXacNhan', 64, N'Khách hàng đặt hàng', '2026-10-19T08:47:33'),
(710, 188, 'ChoXacNhan', 'DaXacNhan', 5, N'Đã gọi điện xác nhận với khách', '2026-10-19T16:58:09'),
(711, 188, 'DaXacNhan', 'DangGiao', 6, N'Đã bàn giao cho đơn vị vận chuyển', '2026-10-20T02:46:53'),
(712, 188, 'DangGiao', 'DaGiao', 6, N'Giao hàng thành công', '2026-10-20T12:35:37'),
(713, 189, NULL, 'ChoXacNhan', 31, N'Khách hàng đặt hàng', '2026-10-19T12:43:52'),
(714, 190, NULL, 'ChoXacNhan', 41, N'Khách hàng đặt hàng', '2026-10-19T12:53:10'),
(715, 190, 'ChoXacNhan', 'DaXacNhan', 6, N'Đã gọi điện xác nhận với khách', '2026-10-19T20:02:22'),
(716, 190, 'DaXacNhan', 'DangGiao', 3, N'Đã bàn giao cho đơn vị vận chuyển', '2026-10-20T04:37:25'),
(717, 191, NULL, 'ChoXacNhan', 17, N'Khách hàng đặt hàng', '2026-10-19T15:55:22'),
(718, 191, 'ChoXacNhan', 'DaXacNhan', 6, N'Đã gọi điện xác nhận với khách', '2026-10-19T22:19:01'),
(719, 192, NULL, 'ChoXacNhan', 53, N'Khách hàng đặt hàng', '2026-10-19T16:03:33'),
(720, 192, 'ChoXacNhan', 'DaHuy', 53, N'Muốn thay đổi địa chỉ nhận hàng', '2026-10-19T23:41:29');
INSERT INTO LichSuDonHang (MaLichSu, MaDonHang, TrangThaiCu, TrangThaiMoi, MaTaiKhoan, GhiChu, ThoiGian) VALUES
(721, 193, NULL, 'ChoXacNhan', 33, N'Khách hàng đặt hàng', '2026-10-19T16:12:39'),
(722, 194, NULL, 'ChoXacNhan', 25, N'Khách hàng đặt hàng', '2026-10-19T17:32:37'),
(723, 194, 'ChoXacNhan', 'DaXacNhan', 5, N'Đã gọi điện xác nhận với khách', '2026-10-19T23:31:57'),
(724, 195, NULL, 'ChoXacNhan', 20, N'Khách hàng đặt hàng', '2026-10-19T20:03:01'),
(725, 195, 'ChoXacNhan', 'DaXacNhan', 6, N'Đã gọi điện xác nhận với khách', '2026-10-20T01:24:45'),
(726, 195, 'DaXacNhan', 'DangGiao', 5, N'Đã bàn giao cho đơn vị vận chuyển', '2026-10-20T07:50:51'),
(727, 196, NULL, 'ChoXacNhan', 7, N'Khách hàng đặt hàng', '2026-10-20T11:57:49'),
(728, 197, NULL, 'ChoXacNhan', 7, N'Khách hàng đặt hàng', '2026-10-20T12:56:33'),
(729, 197, 'ChoXacNhan', 'DaXacNhan', 5, N'Đã gọi điện xác nhận với khách', '2026-10-20T14:04:54');
SET IDENTITY_INSERT LichSuDonHang OFF;
GO

/* ---- 5.15 DanhGia: Đánh giá sản phẩm (chỉ cho sản phẩm trong đơn Đã giao) - 111 dòng ---- */
SET IDENTITY_INSERT DanhGia ON;
INSERT INTO DanhGia (MaDanhGia, MaDonHang, MaSanPham, SoSao, NoiDung, NgayDanhGia, PhanHoi, NgayPhanHoi, TrangThai) VALUES
(1, 3, 9, 5, N'Thiết kế đẹp, sang trọng, cả nhà đều thích.', '2025-11-08T11:29:13', N'Cảm ơn anh/chị đã tin tưởng và ủng hộ cửa hàng!', '2025-11-09T11:29:13', 1),
(2, 5, 68, 3, N'Giao hàng trễ hẹn 1 ngày, sản phẩm thì bình thường.', '2025-11-11T11:40:44', N'Cảm ơn anh/chị đã phản hồi, cửa hàng sẽ cải thiện dịch vụ giao hàng.', '2025-11-12T15:40:44', 1),
(3, 6, 9, 3, N'Giao hàng trễ hẹn 1 ngày, sản phẩm thì bình thường.', '2025-11-13T05:48:44', N'Cảm ơn anh/chị đã phản hồi, cửa hàng sẽ cải thiện dịch vụ giao hàng.', '2025-11-13T21:48:44', 1),
(4, 1, 16, 4, N'Máy chạy tốt, mong shop có thêm quà tặng kèm.', '2025-11-14T07:02:30', NULL, NULL, 1),
(5, 9, 77, 2, N'Giao sai màu so với đơn đặt, phải đổi lại mất thời gian.', '2025-11-22T18:00:10', N'Cửa hàng rất tiếc về trải nghiệm này, bộ phận CSKH sẽ liên hệ hỗ trợ anh/chị ngay.', '2025-11-22T20:00:10', 1),
(6, 11, 7, 2, N'Nội dung quảng cáo trang khác - đã bị ẩn bởi quản trị viên.', '2025-11-25T13:40:17', N'Cửa hàng rất tiếc về trải nghiệm này, bộ phận CSKH sẽ liên hệ hỗ trợ anh/chị ngay.', '2025-11-26T02:40:17', 0),
(7, 12, 4, 5, N'Nội dung quảng cáo trang khác - đã bị ẩn bởi quản trị viên.', '2025-12-03T22:48:12', NULL, NULL, 0),
(8, 16, 49, 2, N'Máy chạy hơi ồn, đã liên hệ shop để được hỗ trợ.', '2025-12-09T20:56:23', N'Cửa hàng rất tiếc về trải nghiệm này, bộ phận CSKH sẽ liên hệ hỗ trợ anh/chị ngay.', '2025-12-10T22:56:23', 1),
(9, 17, 40, 5, N'Giá tốt hơn ngoài cửa hàng, giao trong ngày. Tuyệt vời!', '2025-12-11T01:05:14', N'Cảm ơn anh/chị đã tin tưởng và ủng hộ cửa hàng!', '2025-12-11T02:05:14', 1),
(10, 20, 57, 5, N'Thiết kế đẹp, sang trọng, cả nhà đều thích.', '2025-12-19T12:33:30', NULL, NULL, 1),
(11, 19, 47, 5, N'Thiết kế đẹp, sang trọng, cả nhà đều thích.', '2025-12-22T04:51:48', NULL, NULL, 1),
(12, 21, 9, 5, N'Máy chạy êm, tiết kiệm điện hơn máy cũ nhiều.', '2025-12-25T17:52:53', N'Cảm ơn anh/chị đã tin tưởng và ủng hộ cửa hàng!', '2025-12-25T18:52:53', 1),
(13, 24, 19, 5, N'Thiết kế đẹp, sang trọng, cả nhà đều thích.', '2025-12-29T03:50:31', NULL, NULL, 1),
(14, 23, 20, 5, N'Thiết kế đẹp, sang trọng, cả nhà đều thích.', '2026-01-01T09:47:56', NULL, NULL, 1),
(15, 26, 27, 5, N'Giá tốt hơn ngoài cửa hàng, giao trong ngày. Tuyệt vời!', '2026-01-02T15:47:16', N'Cảm ơn anh/chị đã tin tưởng và ủng hộ cửa hàng!', '2026-01-03T14:47:16', 1),
(16, 25, 19, 5, N'Máy chạy êm, tiết kiệm điện hơn máy cũ nhiều.', '2026-01-04T03:34:53', NULL, NULL, 1),
(17, 27, 69, 3, N'Giao hàng trễ hẹn 1 ngày, sản phẩm thì bình thường.', '2026-01-06T22:50:19', N'Cảm ơn anh/chị đã phản hồi, cửa hàng sẽ cải thiện dịch vụ giao hàng.', '2026-01-07T16:50:19', 1),
(18, 32, 77, 5, N'Dùng được 2 tuần rồi, rất hài lòng. Sẽ ủng hộ shop tiếp.', '2026-01-10T22:21:51', N'Cảm ơn anh/chị đã tin tưởng và ủng hộ cửa hàng!', '2026-01-11T23:21:51', 1),
(19, 34, 52, 4, N'Hàng đẹp, đúng mẫu, nhân viên tư vấn nhiệt tình.', '2026-01-15T14:09:31', N'Cảm ơn anh/chị đã góp ý, cửa hàng sẽ cải thiện để phục vụ tốt hơn.', '2026-01-15T16:09:31', 1),
(20, 36, 60, 4, N'Sản phẩm tốt, giao hàng hơi chậm một chút.', '2026-01-19T10:45:42', NULL, NULL, 1),
(21, 41, 54, 4, N'Máy chạy tốt, mong shop có thêm quà tặng kèm.', '2026-01-27T15:40:54', NULL, NULL, 1),
(22, 43, 4, 5, N'Đóng gói cẩn thận, hàng chính hãng, có tem bảo hành đầy đủ.', '2026-02-05T13:14:03', N'Cảm ơn anh/chị đã tin tưởng và ủng hộ cửa hàng!', '2026-02-05T19:14:03', 1),
(23, 48, 67, 3, N'Dùng được, nhưng hơi ồn hơn mình nghĩ.', '2026-02-05T13:50:33', N'Cảm ơn anh/chị đã phản hồi, cửa hàng sẽ cải thiện dịch vụ giao hàng.', '2026-02-06T03:50:33', 1),
(24, 44, 6, 5, N'Giá tốt hơn ngoài cửa hàng, giao trong ngày. Tuyệt vời!', '2026-02-06T08:26:15', NULL, NULL, 1),
(25, 51, 15, 4, N'Sản phẩm tốt, giao hàng hơi chậm một chút.', '2026-02-12T13:02:16', N'Cảm ơn anh/chị đã góp ý, cửa hàng sẽ cải thiện để phục vụ tốt hơn.', '2026-02-12T20:02:16', 1),
(26, 52, 1, 5, N'Chất lượng xứng đáng với giá tiền, 10 điểm.', '2026-02-14T08:56:33', NULL, NULL, 1),
(27, 54, 2, 5, N'Đóng gói cẩn thận, hàng chính hãng, có tem bảo hành đầy đủ.', '2026-02-20T03:50:43', N'Cảm ơn anh/chị đã tin tưởng và ủng hộ cửa hàng!', '2026-02-20T19:50:43', 1),
(28, 60, 3, 4, NULL, '2026-02-22T10:45:08', N'Cảm ơn anh/chị đã góp ý, cửa hàng sẽ cải thiện để phục vụ tốt hơn.', '2026-02-23T13:45:08', 1),
(29, 63, 8, 4, NULL, '2026-02-28T22:30:44', N'Cảm ơn anh/chị đã góp ý, cửa hàng sẽ cải thiện để phục vụ tốt hơn.', '2026-03-01T20:30:44', 1),
(30, 65, 9, 5, N'Dùng được 2 tuần rồi, rất hài lòng. Sẽ ủng hộ shop tiếp.', '2026-03-07T23:48:06', N'Cảm ơn anh/chị đã tin tưởng và ủng hộ cửa hàng!', '2026-03-08T09:48:06', 1),
(31, 66, 21, 4, N'Dùng ổn, chỉ có hướng dẫn sử dụng hơi khó hiểu.', '2026-03-12T10:38:49', NULL, NULL, 1),
(32, 68, 1, 3, N'Giao hàng trễ hẹn 1 ngày, sản phẩm thì bình thường.', '2026-03-19T07:54:51', N'Cảm ơn anh/chị đã phản hồi, cửa hàng sẽ cải thiện dịch vụ giao hàng.', '2026-03-20T11:54:51', 1),
(33, 73, 66, 4, N'Sản phẩm tốt, giao hàng hơi chậm một chút.', '2026-03-30T09:56:57', N'Cảm ơn anh/chị đã góp ý, cửa hàng sẽ cải thiện để phục vụ tốt hơn.', '2026-03-31T12:56:57', 1),
(34, 72, 68, 5, NULL, '2026-03-31T19:57:54', N'Cảm ơn anh/chị đã tin tưởng và ủng hộ cửa hàng!', '2026-04-01T01:57:54', 1),
(35, 75, 65, 4, N'Hàng đẹp, đúng mẫu, nhân viên tư vấn nhiệt tình.', '2026-04-07T19:34:59', N'Cảm ơn anh/chị đã góp ý, cửa hàng sẽ cải thiện để phục vụ tốt hơn.', '2026-04-08T16:34:59', 1),
(36, 77, 19, 5, N'Sản phẩm rất tốt, đúng như mô tả. Giao hàng nhanh, nhân viên lắp đặt nhiệt tình.', '2026-04-14T03:18:26', NULL, NULL, 1),
(37, 76, 13, 5, N'Thiết kế đẹp, sang trọng, cả nhà đều thích.', '2026-04-15T00:11:40', N'Cảm ơn anh/chị đã tin tưởng và ủng hộ cửa hàng!', '2026-04-15T21:11:40', 1),
(38, 76, 71, 4, N'Hàng đẹp, đúng mẫu, nhân viên tư vấn nhiệt tình.', '2026-04-17T03:11:40', N'Cảm ơn anh/chị đã góp ý, cửa hàng sẽ cải thiện để phục vụ tốt hơn.', '2026-04-17T19:11:40', 1),
(39, 79, 18, 5, N'Dùng được 2 tuần rồi, rất hài lòng. Sẽ ủng hộ shop tiếp.', '2026-04-17T23:35:26', NULL, NULL, 1),
(40, 78, 61, 4, N'Chất lượng tốt nhưng hộp hơi móp nhẹ khi nhận.', '2026-04-21T00:00:15', N'Cảm ơn anh/chị đã góp ý, cửa hàng sẽ cải thiện để phục vụ tốt hơn.', '2026-04-22T02:00:15', 1);
INSERT INTO DanhGia (MaDanhGia, MaDonHang, MaSanPham, SoSao, NoiDung, NgayDanhGia, PhanHoi, NgayPhanHoi, TrangThai) VALUES
(41, 82, 66, 1, N'Sản phẩm bị lỗi sau vài ngày sử dụng, đang chờ bảo hành.', '2026-04-22T21:20:27', N'Cửa hàng thành thật xin lỗi, kỹ thuật viên sẽ liên hệ để bảo hành/đổi mới cho anh/chị trong 24h.', '2026-04-23T06:20:27', 1),
(42, 79, 17, 5, N'Giá tốt hơn ngoài cửa hàng, giao trong ngày. Tuyệt vời!', '2026-04-23T00:35:26', N'Cảm ơn anh/chị đã tin tưởng và ủng hộ cửa hàng!', '2026-04-23T14:35:26', 1),
(43, 80, 45, 3, N'Dùng được, nhưng hơi ồn hơn mình nghĩ.', '2026-04-25T12:24:10', N'Cảm ơn anh/chị đã phản hồi, cửa hàng sẽ cải thiện dịch vụ giao hàng.', '2026-04-25T13:24:10', 1),
(44, 82, 64, 5, N'Chất lượng xứng đáng với giá tiền, 10 điểm.', '2026-04-28T10:20:27', NULL, NULL, 1),
(45, 80, 67, 4, N'Sản phẩm tốt, giao hàng hơi chậm một chút.', '2026-04-28T10:24:10', NULL, NULL, 1),
(46, 84, 4, 5, N'Đóng gói cẩn thận, hàng chính hãng, có tem bảo hành đầy đủ.', '2026-05-01T04:16:04', NULL, NULL, 1),
(47, 87, 20, 2, N'Máy chạy hơi ồn, đã liên hệ shop để được hỗ trợ.', '2026-05-04T16:00:41', N'Cửa hàng rất tiếc về trải nghiệm này, bộ phận CSKH sẽ liên hệ hỗ trợ anh/chị ngay.', '2026-05-05T02:00:41', 1),
(48, 86, 14, 5, N'Giá tốt hơn ngoài cửa hàng, giao trong ngày. Tuyệt vời!', '2026-05-06T06:53:02', NULL, NULL, 1),
(49, 92, 56, 3, N'Sản phẩm tạm được, chưa thấy gì nổi bật so với giá.', '2026-05-08T14:40:58', N'Cảm ơn anh/chị đã phản hồi, cửa hàng sẽ cải thiện dịch vụ giao hàng.', '2026-05-09T17:40:58', 1),
(50, 89, 64, 5, N'Chất lượng xứng đáng với giá tiền, 10 điểm.', '2026-05-09T18:05:09', N'Cảm ơn anh/chị đã tin tưởng và ủng hộ cửa hàng!', '2026-05-09T20:05:09', 1),
(51, 94, 55, 4, N'Chất lượng tốt nhưng hộp hơi móp nhẹ khi nhận.', '2026-05-11T05:54:35', NULL, NULL, 1),
(52, 87, 31, 3, N'Giao hàng trễ hẹn 1 ngày, sản phẩm thì bình thường.', '2026-05-11T07:00:41', N'Cảm ơn anh/chị đã phản hồi, cửa hàng sẽ cải thiện dịch vụ giao hàng.', '2026-05-11T21:00:41', 1),
(53, 90, 19, 5, N'Dùng được 2 tuần rồi, rất hài lòng. Sẽ ủng hộ shop tiếp.', '2026-05-13T11:17:22', N'Cảm ơn anh/chị đã tin tưởng và ủng hộ cửa hàng!', '2026-05-14T12:17:22', 1),
(54, 96, 64, 5, N'Dùng được 2 tuần rồi, rất hài lòng. Sẽ ủng hộ shop tiếp.', '2026-05-14T23:38:27', NULL, NULL, 1),
(55, 95, 63, 5, N'Máy chạy êm, tiết kiệm điện hơn máy cũ nhiều.', '2026-05-19T17:53:21', NULL, NULL, 1),
(56, 101, 8, 5, N'Đóng gói cẩn thận, hàng chính hãng, có tem bảo hành đầy đủ.', '2026-05-24T19:05:48', N'Cảm ơn anh/chị đã tin tưởng và ủng hộ cửa hàng!', '2026-05-26T00:05:48', 1),
(57, 97, 69, 5, NULL, '2026-05-25T06:43:45', NULL, NULL, 1),
(58, 101, 69, 3, N'Giao hàng trễ hẹn 1 ngày, sản phẩm thì bình thường.', '2026-05-26T06:05:48', N'Cảm ơn anh/chị đã phản hồi, cửa hàng sẽ cải thiện dịch vụ giao hàng.', '2026-05-26T10:05:48', 1),
(59, 100, 48, 4, N'Chất lượng tốt nhưng hộp hơi móp nhẹ khi nhận.', '2026-05-26T13:53:16', N'Cảm ơn anh/chị đã góp ý, cửa hàng sẽ cải thiện để phục vụ tốt hơn.', '2026-05-27T13:53:16', 1),
(60, 97, 26, 5, N'Chất lượng xứng đáng với giá tiền, 10 điểm.', '2026-05-26T21:43:45', N'Cảm ơn anh/chị đã tin tưởng và ủng hộ cửa hàng!', '2026-05-27T21:43:45', 1),
(61, 98, 19, 5, N'Sản phẩm rất tốt, đúng như mô tả. Giao hàng nhanh, nhân viên lắp đặt nhiệt tình.', '2026-05-27T14:43:32', NULL, NULL, 1),
(62, 105, 32, 5, NULL, '2026-06-02T18:49:40', NULL, NULL, 1),
(63, 106, 13, 5, N'Sản phẩm rất tốt, đúng như mô tả. Giao hàng nhanh, nhân viên lắp đặt nhiệt tình.', '2026-06-06T07:39:11', NULL, NULL, 1),
(64, 109, 56, 5, N'Giá tốt hơn ngoài cửa hàng, giao trong ngày. Tuyệt vời!', '2026-06-11T15:33:55', N'Cảm ơn anh/chị đã tin tưởng và ủng hộ cửa hàng!', '2026-06-12T01:33:55', 1),
(65, 113, 59, 5, N'Sản phẩm rất tốt, đúng như mô tả. Giao hàng nhanh, nhân viên lắp đặt nhiệt tình.', '2026-06-13T02:38:46', NULL, NULL, 1),
(66, 118, 11, 5, N'Đóng gói cẩn thận, hàng chính hãng, có tem bảo hành đầy đủ.', '2026-06-24T10:19:29', NULL, NULL, 1),
(67, 123, 43, 5, N'Sản phẩm rất tốt, đúng như mô tả. Giao hàng nhanh, nhân viên lắp đặt nhiệt tình.', '2026-06-30T06:35:59', NULL, NULL, 1),
(68, 122, 17, 4, N'Chất lượng tốt nhưng hộp hơi móp nhẹ khi nhận.', '2026-07-02T17:22:10', NULL, NULL, 1),
(69, 121, 62, 5, N'Sản phẩm rất tốt, đúng như mô tả. Giao hàng nhanh, nhân viên lắp đặt nhiệt tình.', '2026-07-03T15:44:11', N'Cảm ơn anh/chị đã tin tưởng và ủng hộ cửa hàng!', '2026-07-04T10:44:11', 1),
(70, 123, 33, 4, N'Dùng ổn, chỉ có hướng dẫn sử dụng hơi khó hiểu.', '2026-07-04T05:35:59', N'Cảm ơn anh/chị đã góp ý, cửa hàng sẽ cải thiện để phục vụ tốt hơn.', '2026-07-05T10:35:59', 1),
(71, 126, 71, 4, NULL, '2026-07-13T12:06:40', NULL, NULL, 1),
(72, 125, 67, 4, N'Sản phẩm tốt, giao hàng hơi chậm một chút.', '2026-07-13T14:39:03', NULL, NULL, 1),
(73, 127, 26, 4, N'Chất lượng tốt nhưng hộp hơi móp nhẹ khi nhận.', '2026-07-20T04:26:58', NULL, NULL, 1),
(74, 134, 60, 2, N'Giao sai màu so với đơn đặt, phải đổi lại mất thời gian.', '2026-07-25T16:36:24', N'Cửa hàng rất tiếc về trải nghiệm này, bộ phận CSKH sẽ liên hệ hỗ trợ anh/chị ngay.', '2026-07-26T15:36:24', 1),
(75, 134, 6, 2, N'Giao sai màu so với đơn đặt, phải đổi lại mất thời gian.', '2026-07-25T21:36:24', N'Cửa hàng rất tiếc về trải nghiệm này, bộ phận CSKH sẽ liên hệ hỗ trợ anh/chị ngay.', '2026-07-26T17:36:24', 1),
(76, 137, 32, 4, N'Máy chạy tốt, mong shop có thêm quà tặng kèm.', '2026-07-29T05:12:47', NULL, NULL, 1),
(77, 136, 43, 5, N'Thiết kế đẹp, sang trọng, cả nhà đều thích.', '2026-07-29T14:49:30', NULL, NULL, 1),
(78, 135, 38, 5, N'Giá tốt hơn ngoài cửa hàng, giao trong ngày. Tuyệt vời!', '2026-07-31T16:16:00', N'Cảm ơn anh/chị đã tin tưởng và ủng hộ cửa hàng!', '2026-08-01T00:16:00', 1),
(79, 132, 66, 5, N'Chất lượng xứng đáng với giá tiền, 10 điểm.', '2026-07-31T19:05:54', NULL, NULL, 1),
(80, 133, 48, 1, N'Giao hàng quá chậm, thái độ shipper chưa tốt.', '2026-08-01T00:30:13', N'Cửa hàng thành thật xin lỗi, kỹ thuật viên sẽ liên hệ để bảo hành/đổi mới cho anh/chị trong 24h.', '2026-08-01T02:30:13', 1);
INSERT INTO DanhGia (MaDanhGia, MaDonHang, MaSanPham, SoSao, NoiDung, NgayDanhGia, PhanHoi, NgayPhanHoi, TrangThai) VALUES
(81, 134, 52, 4, N'Dùng ổn, chỉ có hướng dẫn sử dụng hơi khó hiểu.', '2026-08-02T00:36:24', NULL, NULL, 1),
(82, 137, 20, 5, N'Dùng được 2 tuần rồi, rất hài lòng. Sẽ ủng hộ shop tiếp.', '2026-08-02T11:12:47', N'Cảm ơn anh/chị đã tin tưởng và ủng hộ cửa hàng!', '2026-08-02T17:12:47', 1),
(83, 136, 58, 5, N'Máy chạy êm, tiết kiệm điện hơn máy cũ nhiều.', '2026-08-06T12:49:30', N'Cảm ơn anh/chị đã tin tưởng và ủng hộ cửa hàng!', '2026-08-07T16:49:30', 1),
(84, 141, 57, 5, N'Dùng được 2 tuần rồi, rất hài lòng. Sẽ ủng hộ shop tiếp.', '2026-08-08T17:03:52', NULL, NULL, 1),
(85, 141, 40, 3, N'Sản phẩm tạm được, chưa thấy gì nổi bật so với giá.', '2026-08-08T21:03:52', N'Cảm ơn anh/chị đã phản hồi, cửa hàng sẽ cải thiện dịch vụ giao hàng.', '2026-08-09T07:03:52', 1),
(86, 141, 56, 3, N'Giao hàng trễ hẹn 1 ngày, sản phẩm thì bình thường.', '2026-08-09T20:03:52', N'Cảm ơn anh/chị đã phản hồi, cửa hàng sẽ cải thiện dịch vụ giao hàng.', '2026-08-10T00:03:52', 1),
(87, 142, 1, 5, NULL, '2026-08-13T02:16:27', N'Cảm ơn anh/chị đã tin tưởng và ủng hộ cửa hàng!', '2026-08-14T04:16:27', 1),
(88, 144, 66, 5, N'Thiết kế đẹp, sang trọng, cả nhà đều thích.', '2026-08-14T02:23:51', NULL, NULL, 1),
(89, 144, 65, 4, N'Máy chạy tốt, mong shop có thêm quà tặng kèm.', '2026-08-15T00:23:51', NULL, NULL, 1),
(90, 146, 21, 4, N'Máy chạy tốt, mong shop có thêm quà tặng kèm.', '2026-08-20T10:08:56', NULL, NULL, 1),
(91, 145, 43, 3, N'Giao hàng trễ hẹn 1 ngày, sản phẩm thì bình thường.', '2026-08-28T06:54:21', N'Cảm ơn anh/chị đã phản hồi, cửa hàng sẽ cải thiện dịch vụ giao hàng.', '2026-08-28T11:54:21', 1),
(92, 147, 69, 5, N'Chất lượng xứng đáng với giá tiền, 10 điểm.', '2026-08-30T10:23:16', NULL, NULL, 1),
(93, 148, 9, 5, N'Thiết kế đẹp, sang trọng, cả nhà đều thích.', '2026-09-02T10:17:22', N'Cảm ơn anh/chị đã tin tưởng và ủng hộ cửa hàng!', '2026-09-03T02:17:22', 1),
(94, 150, 67, 5, N'Đóng gói cẩn thận, hàng chính hãng, có tem bảo hành đầy đủ.', '2026-09-03T20:46:25', N'Cảm ơn anh/chị đã tin tưởng và ủng hộ cửa hàng!', '2026-09-03T23:46:25', 1),
(95, 152, 49, 5, N'Chất lượng xứng đáng với giá tiền, 10 điểm.', '2026-09-07T12:43:53', NULL, NULL, 1),
(96, 154, 48, 4, NULL, '2026-09-09T10:57:17', NULL, NULL, 1),
(97, 151, 47, 5, N'Dùng được 2 tuần rồi, rất hài lòng. Sẽ ủng hộ shop tiếp.', '2026-09-10T14:59:09', NULL, NULL, 1),
(98, 152, 67, 2, N'Giao sai màu so với đơn đặt, phải đổi lại mất thời gian.', '2026-09-11T17:43:53', N'Cửa hàng rất tiếc về trải nghiệm này, bộ phận CSKH sẽ liên hệ hỗ trợ anh/chị ngay.', '2026-09-12T17:43:53', 1),
(99, 158, 40, 5, N'Thiết kế đẹp, sang trọng, cả nhà đều thích.', '2026-09-13T05:27:58', NULL, NULL, 1),
(100, 157, 14, 5, NULL, '2026-09-13T22:56:18', N'Cảm ơn anh/chị đã tin tưởng và ủng hộ cửa hàng!', '2026-09-14T09:56:18', 1),
(101, 154, 68, 4, NULL, '2026-09-14T20:57:17', NULL, NULL, 1),
(102, 159, 39, 5, N'Dùng được 2 tuần rồi, rất hài lòng. Sẽ ủng hộ shop tiếp.', '2026-09-15T19:24:30', NULL, NULL, 1),
(103, 160, 49, 4, N'Sản phẩm tốt, giao hàng hơi chậm một chút.', '2026-09-17T06:18:34', N'Cảm ơn anh/chị đã góp ý, cửa hàng sẽ cải thiện để phục vụ tốt hơn.', '2026-09-17T18:18:34', 1),
(104, 156, 32, 4, N'Dùng ổn, chỉ có hướng dẫn sử dụng hơi khó hiểu.', '2026-09-17T12:56:41', N'Cảm ơn anh/chị đã góp ý, cửa hàng sẽ cải thiện để phục vụ tốt hơn.', '2026-09-17T14:56:41', 1),
(105, 156, 23, 4, N'Chất lượng tốt nhưng hộp hơi móp nhẹ khi nhận.', '2026-09-17T13:56:41', NULL, NULL, 1),
(106, 161, 34, 5, N'Giá tốt hơn ngoài cửa hàng, giao trong ngày. Tuyệt vời!', '2026-09-28T18:09:32', NULL, NULL, 1),
(107, 168, 60, 4, N'Hàng đẹp, đúng mẫu, nhân viên tư vấn nhiệt tình.', '2026-10-10T06:54:06', NULL, NULL, 1),
(108, 167, 68, 5, NULL, '2026-10-15T17:44:48', NULL, NULL, 1),
(109, 169, 39, 4, N'Hàng đẹp, đúng mẫu, nhân viên tư vấn nhiệt tình.', '2026-10-15T20:47:58', NULL, NULL, 1),
(110, 177, 48, 5, N'Dùng được 2 tuần rồi, rất hài lòng. Sẽ ủng hộ shop tiếp.', '2026-10-18T08:48:22', NULL, NULL, 1),
(111, 181, 71, 5, N'Đóng gói cẩn thận, hàng chính hãng, có tem bảo hành đầy đủ.', '2026-10-19T22:02:19', NULL, NULL, 1);
SET IDENTITY_INSERT DanhGia OFF;
GO

/* ---- 5.16 GioHang: Giỏ hàng hiện tại của khách - 43 dòng ---- */
SET IDENTITY_INSERT GioHang ON;
INSERT INTO GioHang (MaGioHang, MaTaiKhoan, MaSanPham, SoLuong, NgayThem) VALUES
(1, 35, 72, 1, '2026-10-18T10:12:59'),
(2, 35, 39, 1, '2026-10-13T05:15:52'),
(3, 38, 47, 1, '2026-10-09T19:16:24'),
(4, 29, 3, 1, '2026-10-19T13:55:53'),
(5, 29, 40, 1, '2026-10-20T09:11:28'),
(6, 29, 71, 1, '2026-10-14T05:51:04'),
(7, 64, 19, 1, '2026-10-12T21:11:56'),
(8, 31, 40, 2, '2026-10-14T22:07:58'),
(9, 31, 2, 1, '2026-10-20T03:27:00'),
(10, 16, 76, 1, '2026-10-20T05:27:42'),
(11, 16, 65, 1, '2026-10-20T04:28:33'),
(12, 39, 20, 2, '2026-10-20T05:44:30'),
(13, 39, 43, 1, '2026-10-15T13:14:38'),
(14, 39, 59, 1, '2026-10-11T03:19:11'),
(15, 41, 59, 1, '2026-10-19T21:49:43'),
(16, 41, 17, 1, '2026-10-10T23:18:31'),
(17, 53, 45, 1, '2026-10-16T04:43:48'),
(18, 50, 65, 1, '2026-10-14T15:50:07'),
(19, 50, 52, 1, '2026-10-12T10:36:06'),
(20, 61, 41, 1, '2026-10-14T03:49:40'),
(21, 18, 16, 1, '2026-10-19T03:23:35'),
(22, 65, 3, 1, '2026-10-16T15:39:35'),
(23, 26, 27, 1, '2026-10-12T12:46:05'),
(24, 26, 23, 1, '2026-10-13T03:28:11'),
(25, 26, 17, 1, '2026-10-14T17:50:58'),
(26, 49, 70, 1, '2026-10-18T22:56:18'),
(27, 42, 69, 1, '2026-10-08T22:48:22'),
(28, 42, 60, 1, '2026-10-10T15:56:57'),
(29, 42, 19, 1, '2026-10-13T17:37:02'),
(30, 12, 24, 1, '2026-10-19T11:44:31'),
(31, 21, 68, 1, '2026-10-13T03:02:37'),
(32, 21, 28, 1, '2026-10-18T17:55:42'),
(33, 21, 50, 1, '2026-10-12T08:15:13'),
(34, 14, 33, 1, '2026-10-13T07:52:52'),
(35, 14, 10, 2, '2026-10-18T08:19:02'),
(36, 45, 37, 1, '2026-10-12T13:28:44'),
(37, 45, 66, 1, '2026-10-18T17:54:25'),
(38, 45, 74, 2, '2026-10-11T13:08:18'),
(39, 33, 53, 1, '2026-10-11T15:27:59'),
(40, 47, 1, 1, '2026-10-11T16:05:36');
INSERT INTO GioHang (MaGioHang, MaTaiKhoan, MaSanPham, SoLuong, NgayThem) VALUES
(41, 47, 36, 1, '2026-10-10T19:42:18'),
(42, 47, 28, 1, '2026-10-08T23:27:29'),
(43, 7, 6, 1, '2026-10-11T17:30:00');
SET IDENTITY_INSERT GioHang OFF;
GO
/* =====================================================================================
   PHẦN 6. KIỂM TRA TÍNH TOÀN VẸN CỦA DỮ LIỆU MẪU
   Mỗi dòng kết quả là một quy tắc nghiệp vụ; cột SoDongLoi PHẢI bằng 0.
   (Ràng buộc PK/FK/UNIQUE/CHECK đã được SQL Server kiểm tra khi INSERT; phần này kiểm tra
   các quy tắc liên bảng mà ràng buộc đơn lẻ không diễn đạt được.)
===================================================================================== */
USE QuanLyDienGiaDung;
GO
SELECT N'01. TongTienHang = tổng ThanhTien của ChiTietDonHang' AS QuyTacKiemTra, COUNT(*) AS SoDongLoi
FROM (SELECT dh.MaDonHang
      FROM DonHang dh JOIN ChiTietDonHang ct ON ct.MaDonHang = dh.MaDonHang
      GROUP BY dh.MaDonHang, dh.TongTienHang
      HAVING dh.TongTienHang <> SUM(ct.ThanhTien)) x
UNION ALL
SELECT N'02. Đơn hàng nào cũng có ít nhất 1 dòng chi tiết', COUNT(*)
FROM DonHang dh WHERE NOT EXISTS (SELECT 1 FROM ChiTietDonHang ct WHERE ct.MaDonHang = dh.MaDonHang)
UNION ALL
SELECT N'03. SoLuongTon = tổng nhập kho - tổng bán (đơn chưa hủy)', COUNT(*)
FROM SanPham sp
WHERE sp.SoLuongTon <> ISNULL((SELECT SUM(c.SoLuong) FROM ChiTietPhieuNhap c WHERE c.MaSanPham = sp.MaSanPham), 0)
                     - ISNULL((SELECT SUM(ct.SoLuong) FROM ChiTietDonHang ct JOIN DonHang dh ON dh.MaDonHang = ct.MaDonHang
                               WHERE ct.MaSanPham = sp.MaSanPham AND dh.TrangThai <> 'DaHuy'), 0)
UNION ALL
SELECT N'04. KhuyenMai.DaSuDung = số đơn chưa hủy đã dùng mã', COUNT(*)
FROM KhuyenMai km
WHERE km.DaSuDung <> (SELECT COUNT(*) FROM DonHang dh WHERE dh.MaKhuyenMai = km.MaKhuyenMai AND dh.TrangThai <> 'DaHuy')
UNION ALL
SELECT N'05. Mã giảm giá dùng trong thời hạn và đạt giá trị tối thiểu', COUNT(*)
FROM DonHang dh JOIN KhuyenMai km ON km.MaKhuyenMai = dh.MaKhuyenMai
WHERE dh.NgayDat NOT BETWEEN km.NgayBatDau AND km.NgayKetThuc OR dh.TongTienHang < km.DonHangToiThieu
UNION ALL
SELECT N'06. Trạng thái đơn = trạng thái mới nhất trong LichSuDonHang', COUNT(*)
FROM DonHang dh
CROSS APPLY (SELECT TOP 1 ls.TrangThaiMoi FROM LichSuDonHang ls
             WHERE ls.MaDonHang = dh.MaDonHang ORDER BY ls.ThoiGian DESC, ls.MaLichSu DESC) l
WHERE l.TrangThaiMoi <> dh.TrangThai
UNION ALL
SELECT N'07. Đánh giá chỉ thuộc đơn hàng Đã giao', COUNT(*)
FROM DanhGia dg JOIN DonHang dh ON dh.MaDonHang = dg.MaDonHang
WHERE dh.TrangThai <> 'DaGiao'
UNION ALL
SELECT N'08. Đơn hàng chỉ do tài khoản Khách hàng đặt', COUNT(*)
FROM DonHang dh JOIN TaiKhoan tk ON tk.MaTaiKhoan = dh.MaTaiKhoan
WHERE tk.MaVaiTro <> 3
UNION ALL
SELECT N'09. Mỗi sản phẩm có đúng 1 ảnh chính', COUNT(*)
FROM SanPham sp
WHERE NOT EXISTS (SELECT 1 FROM HinhAnhSanPham a WHERE a.MaSanPham = sp.MaSanPham AND a.LaAnhChinh = 1)
UNION ALL
SELECT N'10. Phí vận chuyển đúng quy tắc (miễn phí từ 1.000.000đ)', COUNT(*)
FROM DonHang
WHERE PhiVanChuyen <> CASE WHEN TongTienHang >= 1000000 THEN 0 ELSE 30000 END
UNION ALL
SELECT N'11. Thanh toán hợp lệ (COD chưa giao = chưa thanh toán, online hủy = hoàn tiền)', COUNT(*)
FROM DonHang
WHERE (PhuongThucThanhToan = 'COD' AND TrangThai <> 'DaGiao' AND TrangThaiThanhToan <> 'ChuaThanhToan')
   OR (PhuongThucThanhToan <> 'COD' AND TrangThai <> 'DaHuy' AND TrangThaiThanhToan <> 'DaThanhToan')
   OR (PhuongThucThanhToan <> 'COD' AND TrangThai = 'DaHuy' AND TrangThaiThanhToan <> 'DaHoanTien')
UNION ALL
SELECT N'12. Mật khẩu là chuỗi băm PasswordHasher V3 (không lưu văn bản thuần)', COUNT(*)
FROM TaiKhoan
WHERE MatKhauHash NOT LIKE 'AQAAAAIAAYagAAAAE%'
UNION ALL
SELECT N'13. Mỗi khách hàng có đúng 1 địa chỉ mặc định', COUNT(*)
FROM TaiKhoan tk
WHERE tk.MaVaiTro = 3 AND (SELECT COUNT(*) FROM DiaChi d WHERE d.MaTaiKhoan = tk.MaTaiKhoan AND d.LaMacDinh = 1) <> 1;
GO
/* KIỂM TRA CUỐI: đủ 16 bảng, 2 view, 6 stored procedure và mỗi bảng đều có dữ liệu */
DECLARE @SoBang INT = (SELECT COUNT(*) FROM sys.tables WHERE is_ms_shipped = 0),
        @SoView INT = (SELECT COUNT(*) FROM sys.views WHERE is_ms_shipped = 0),
        @SoProc INT = (SELECT COUNT(*) FROM sys.procedures WHERE is_ms_shipped = 0),
        @BangRong INT = (SELECT COUNT(*) FROM sys.tables t
                         WHERE t.is_ms_shipped = 0
                           AND NOT EXISTS (SELECT 1 FROM sys.partitions p
                                           WHERE p.object_id = t.object_id AND p.index_id IN (0, 1) AND p.rows > 0));
SELECT @SoBang AS SoBang, @SoView AS SoView, @SoProc AS SoStoredProcedure, @BangRong AS SoBangChuaCoDuLieu;
IF @SoBang = 16 AND @SoView = 2 AND @SoProc = 6 AND @BangRong = 0
    PRINT N'HOÀN TẤT: database QuanLyDienGiaDung đã tạo đủ 16 bảng, 2 view, 6 stored procedure và dữ liệu mẫu.';
ELSE
    PRINT N'CÓ LỖI: database chưa đầy đủ. Xem thông báo lỗi ĐẦU TIÊN trong tab Messages.';
GO
