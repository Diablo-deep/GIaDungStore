/* =====================================================================================
   ĐỒ ÁN LẬP TRÌNH WEB - WEBSITE QUẢN LÝ CÁC MẶT HÀNG ĐIỆN GIA DỤNG
   File 2/2: KIỂM THỬ CHỨC NĂNG (PHẦN 7) VÀ THỐNG KÊ (PHẦN 8)
   Yêu cầu : đã chạy xong file Database
 ===================================================================================== */
SET NOCOUNT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO
USE QuanLyDienGiaDung;
GO
/* =====================================================================================
   PHẦN 7. TRUY VẤN KIỂM THỬ CHỨC NĂNG CƠ BẢN
   7.1 SELECT  : các truy vấn tương ứng từng trang của website (chỉ đọc).
   7.2 KỊCH BẢN INSERT / UPDATE / DELETE: chạy trong 1 TRANSACTION rồi ROLLBACK
       => xem được kết quả từng bước nhưng KHÔNG làm thay đổi dữ liệu mẫu.
       (Mã IDENTITY đã cấp trong transaction sẽ bị "nhảy số" - đây là hành vi bình thường.)
   7.3 KIỂM THỬ LỖI: cố tình vi phạm quy tắc để thấy database chặn lại đúng.
===================================================================================== */

/* ---------------------------------- 7.1 SELECT ---------------------------------- */

-- (a) Đăng nhập: tìm tài khoản theo tên đăng nhập HOẶC email; C# lấy MatKhauHash để VerifyHashedPassword.
--     Tài khoản TrangThai = 0 (bị khóa) thì từ chối đăng nhập.
DECLARE @DangNhap VARCHAR(100) = 'admin';
SELECT tk.MaTaiKhoan, tk.TenDangNhap, tk.Email, tk.HoTen, tk.MatKhauHash, vt.TenVaiTro, tk.TrangThai
FROM TaiKhoan tk
JOIN VaiTro vt ON vt.MaVaiTro = tk.MaVaiTro
WHERE tk.TenDangNhap = @DangNhap OR tk.Email = @DangNhap;
GO

-- (b) Menu: danh sách loại sản phẩm đang hiển thị kèm số sản phẩm đang bán
SELECT l.MaLoai, l.TenLoai, l.DuongDan,
       (SELECT COUNT(*) FROM SanPham sp WHERE sp.MaLoai = l.MaLoai AND sp.TrangThai = 1) AS SoSanPham
FROM LoaiSanPham l
WHERE l.TrangThai = 1
ORDER BY l.ThuTuHienThi;
GO

-- (c) Trang chủ: 8 sản phẩm nổi bật bán chạy nhất
SELECT TOP 8 MaSanPham, TenSanPham, DuongDan, GiaBan, GiaKhuyenMai, GiaHienTai, PhanTramGiam,
       AnhChinh, DiemTrungBinh, SoLuotDanhGia, SoLuongDaBan
FROM vw_SanPham
WHERE TrangThai = 1 AND NoiBat = 1
ORDER BY SoLuongDaBan DESC, LuotXem DESC;
GO

-- (d) Trang danh mục: lọc theo loại + khoảng giá + thương hiệu, sắp xếp, PHÂN TRANG (OFFSET/FETCH)
DECLARE @DuongDanLoai VARCHAR(120) = 'dieu-hoa',
        @GiaTu DECIMAL(18,0) = 5000000, @GiaDen DECIMAL(18,0) = 12000000,
        @MaThuongHieu INT = NULL,           -- NULL = mọi thương hiệu
        @Trang INT = 1, @SoDongMoiTrang INT = 6;
SELECT MaSanPham, TenSanPham, TenThuongHieu, GiaHienTai, PhanTramGiam, SoLuongTon, AnhChinh, DiemTrungBinh,
       COUNT(*) OVER () AS TongSoKetQua     -- để FE tính số trang
FROM vw_SanPham
WHERE TrangThai = 1
  AND DuongDanLoai = @DuongDanLoai
  AND GiaHienTai BETWEEN @GiaTu AND @GiaDen
  AND (@MaThuongHieu IS NULL OR MaThuongHieu = @MaThuongHieu)
ORDER BY GiaHienTai ASC, MaSanPham
OFFSET (@Trang - 1) * @SoDongMoiTrang ROWS FETCH NEXT @SoDongMoiTrang ROWS ONLY;
GO

-- (e) Tìm kiếm theo từ khóa (tên sản phẩm, mã SKU, thương hiệu)
DECLARE @TuKhoa NVARCHAR(100) = N'inverter';
SELECT MaSanPham, MaSKU, TenSanPham, TenThuongHieu, GiaHienTai, SoLuongTon
FROM vw_SanPham
WHERE TrangThai = 1
  AND (TenSanPham LIKE N'%' + @TuKhoa + N'%' OR MaSKU LIKE '%' + @TuKhoa + '%' OR TenThuongHieu LIKE N'%' + @TuKhoa + N'%')
ORDER BY SoLuongDaBan DESC;
GO

-- (f) Trang chi tiết sản phẩm (theo slug): thông tin + ảnh + thông số (đọc JSON) + đánh giá
DECLARE @Slug VARCHAR(220) = (SELECT DuongDan FROM SanPham WHERE MaSanPham = 1);
SELECT * FROM vw_SanPham WHERE DuongDan = @Slug;
SELECT a.DuongDanAnh, a.LaAnhChinh, a.ThuTu
FROM HinhAnhSanPham a JOIN SanPham sp ON sp.MaSanPham = a.MaSanPham
WHERE sp.DuongDan = @Slug ORDER BY a.ThuTu;
SELECT j.[key] AS ThongSo, j.[value] AS GiaTri      -- OPENJSON cần compatibility level >= 130 (SQL Server 2016+)
FROM SanPham sp CROSS APPLY OPENJSON(sp.ThongSoKyThuat) j
WHERE sp.DuongDan = @Slug;
SELECT dg.SoSao, dg.NoiDung, tk.HoTen AS NguoiDanhGia, dg.NgayDanhGia, dg.PhanHoi, dg.NgayPhanHoi
FROM DanhGia dg
JOIN DonHang dh  ON dh.MaDonHang = dg.MaDonHang
JOIN TaiKhoan tk ON tk.MaTaiKhoan = dh.MaTaiKhoan
JOIN SanPham sp  ON sp.MaSanPham = dg.MaSanPham
WHERE sp.DuongDan = @Slug AND dg.TrangThai = 1
ORDER BY dg.NgayDanhGia DESC;
GO

-- (g) Giỏ hàng của một khách: từng dòng + tạm tính + cảnh báo hết hàng
DECLARE @MaKhach INT = (SELECT TOP 1 MaTaiKhoan FROM GioHang GROUP BY MaTaiKhoan ORDER BY COUNT(*) DESC, MaTaiKhoan);
SELECT gh.MaGioHang, sp.MaSanPham, sp.TenSanPham, v.AnhChinh, gh.SoLuong, v.GiaHienTai,
       gh.SoLuong * v.GiaHienTai AS ThanhTien,
       CASE WHEN sp.TrangThai = 0 THEN N'Ngừng kinh doanh'
            WHEN sp.SoLuongTon < gh.SoLuong THEN N'Không đủ hàng'
            ELSE N'Còn hàng' END AS TinhTrang
FROM GioHang gh
JOIN SanPham sp   ON sp.MaSanPham = gh.MaSanPham
JOIN vw_SanPham v ON v.MaSanPham = gh.MaSanPham
WHERE gh.MaTaiKhoan = @MaKhach;
SELECT COUNT(*) AS SoMatHang, SUM(gh.SoLuong) AS TongSoLuong, SUM(gh.SoLuong * COALESCE(sp.GiaKhuyenMai, sp.GiaBan)) AS TamTinh
FROM GioHang gh JOIN SanPham sp ON sp.MaSanPham = gh.MaSanPham
WHERE gh.MaTaiKhoan = @MaKhach;
GO

-- (h) Trang "Đơn hàng của tôi": danh sách đơn + chi tiết 1 đơn + dòng thời gian trạng thái
DECLARE @MaKhach INT = (SELECT TOP 1 MaTaiKhoan FROM DonHang GROUP BY MaTaiKhoan ORDER BY COUNT(*) DESC, MaTaiKhoan);
SELECT MaDonHang, SoDonHang, NgayDat, TongSoLuong, TongThanhToan, TenTrangThai, PhuongThucThanhToan, TrangThaiThanhToan
FROM vw_DonHang WHERE MaTaiKhoan = @MaKhach ORDER BY NgayDat DESC;

DECLARE @MaDon INT = (SELECT MAX(MaDonHang) FROM DonHang WHERE MaTaiKhoan = @MaKhach);
SELECT ct.MaSanPham, sp.TenSanPham, ct.SoLuong, ct.DonGia, ct.ThanhTien
FROM ChiTietDonHang ct JOIN SanPham sp ON sp.MaSanPham = ct.MaSanPham
WHERE ct.MaDonHang = @MaDon;
SELECT ls.ThoiGian, ls.TrangThaiCu, ls.TrangThaiMoi, ISNULL(tk.HoTen, N'Hệ thống') AS NguoiThucHien, ls.GhiChu
FROM LichSuDonHang ls LEFT JOIN TaiKhoan tk ON tk.MaTaiKhoan = ls.MaTaiKhoan
WHERE ls.MaDonHang = @MaDon ORDER BY ls.ThoiGian;
GO

-- (i) Admin: đơn hàng cần xử lý (chưa giao xong, chưa hủy), cũ nhất lên trước
SELECT MaDonHang, SoDonHang, NgayDat, TenKhachHang, SoDienThoaiNhan, TongThanhToan, PhuongThucThanhToan, TenTrangThai,
       DATEDIFF(HOUR, NgayDat, SYSDATETIME()) AS SoGioDaCho
FROM vw_DonHang
WHERE TrangThai IN ('ChoXacNhan', 'DaXacNhan', 'DangGiao')
ORDER BY NgayDat;
GO

-- (j) Admin: danh sách tài khoản theo vai trò
SELECT vt.TenHienThi AS VaiTro, COUNT(*) AS SoTaiKhoan,
       SUM(CASE WHEN tk.TrangThai = 1 THEN 1 ELSE 0 END) AS DangHoatDong,
       SUM(CASE WHEN tk.TrangThai = 0 THEN 1 ELSE 0 END) AS BiKhoa
FROM TaiKhoan tk JOIN VaiTro vt ON vt.MaVaiTro = tk.MaVaiTro
GROUP BY vt.MaVaiTro, vt.TenHienThi
ORDER BY vt.MaVaiTro;
GO

/* --------------------- 7.2 KỊCH BẢN INSERT / UPDATE / DELETE --------------------- */
SET XACT_ABORT OFF;
IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;   -- dọn transaction còn treo từ lần chạy trước (nếu có)
BEGIN TRANSACTION;

    /* INSERT 1 - Khách đăng ký tài khoản (qua sp => vai trò luôn là KhachHang).
       Trong ứng dụng thật, @Hash do C# tạo: new PasswordHasher<TaiKhoan>().HashPassword(tk, "MatKhau").
       Ở đây mượn chuỗi băm của tài khoản admin chỉ để chạy thử. */
    DECLARE @Hash VARCHAR(256) = (SELECT MatKhauHash FROM TaiKhoan WHERE TenDangNhap = 'admin');
    DECLARE @MaKH INT;
    EXEC sp_DangKyKhachHang
         @TenDangNhap = 'khachmoi.demo', @Email = 'khachmoi.demo@gmail.com', @MatKhauHash = @Hash,
         @HoTen = N'Trần Khách Mới', @SoDienThoai = '0909000111', @MaTaiKhoan = @MaKH OUTPUT;
    SELECT N'INSERT 1 - Đăng ký' AS Buoc, tk.MaTaiKhoan, tk.TenDangNhap, tk.HoTen, vt.TenVaiTro, tk.NgayTao
    FROM TaiKhoan tk JOIN VaiTro vt ON vt.MaVaiTro = tk.MaVaiTro WHERE tk.MaTaiKhoan = @MaKH;

    /* INSERT 2 - Thêm địa chỉ giao hàng mặc định */
    INSERT INTO DiaChi (MaTaiKhoan, TenNguoiNhan, SoDienThoai, DiaChiChiTiet, PhuongXa, TinhThanh, LaMacDinh)
    VALUES (@MaKH, N'Trần Khách Mới', '0909000111', N'12 Nguyễn Văn Cừ', N'Phường Ninh Kiều', N'TP. Cần Thơ', 1);
    DECLARE @MaDC INT = SCOPE_IDENTITY();

    /* INSERT 3 - Thêm sản phẩm vào giỏ (gọi 2 lần cùng sản phẩm => cộng dồn số lượng) */
    DECLARE @SP1 INT = (SELECT TOP 1 MaSanPham FROM SanPham WHERE TrangThai = 1 AND MaLoai = 1 AND SoLuongTon >= 5 ORDER BY MaSanPham);
    DECLARE @SP2 INT = (SELECT TOP 1 MaSanPham FROM SanPham WHERE TrangThai = 1 AND MaLoai = 5 AND SoLuongTon >= 5 ORDER BY MaSanPham);
    EXEC sp_ThemVaoGioHang @MaTaiKhoan = @MaKH, @MaSanPham = @SP1, @SoLuong = 1;
    EXEC sp_ThemVaoGioHang @MaTaiKhoan = @MaKH, @MaSanPham = @SP2, @SoLuong = 1;
    EXEC sp_ThemVaoGioHang @MaTaiKhoan = @MaKH, @MaSanPham = @SP2, @SoLuong = 1;   -- SoLuong của SP2 thành 2

    /* UPDATE 1 - Khách sửa số lượng trong giỏ */
    UPDATE GioHang SET SoLuong = 1 WHERE MaTaiKhoan = @MaKH AND MaSanPham = @SP2;
    SELECT N'UPDATE 1 - Giỏ hàng' AS Buoc, gh.MaSanPham, sp.TenSanPham, gh.SoLuong
    FROM GioHang gh JOIN SanPham sp ON sp.MaSanPham = gh.MaSanPham WHERE gh.MaTaiKhoan = @MaKH;

    /* INSERT 4 - Đặt hàng (Checkout): chọn một mã giảm giá còn hiệu lực phù hợp với giỏ (nếu có) */
    DECLARE @TamTinh DECIMAL(18,0) = (SELECT SUM(gh.SoLuong * COALESCE(sp.GiaKhuyenMai, sp.GiaBan))
                                      FROM GioHang gh JOIN SanPham sp ON sp.MaSanPham = gh.MaSanPham
                                      WHERE gh.MaTaiKhoan = @MaKH);
    DECLARE @MaCode VARCHAR(30) = (SELECT TOP 1 MaCode FROM KhuyenMai
                                   WHERE TrangThai = 1 AND SYSDATETIME() BETWEEN NgayBatDau AND NgayKetThuc
                                     AND DaSuDung < SoLuong AND DonHangToiThieu <= @TamTinh
                                   ORDER BY DonHangToiThieu DESC);
    DECLARE @TonTruoc INT = (SELECT SoLuongTon FROM SanPham WHERE MaSanPham = @SP1);
    DECLARE @MaDH INT;
    EXEC sp_DatHang @MaTaiKhoan = @MaKH, @MaDiaChi = @MaDC, @PhuongThucThanhToan = 'COD',
                    @MaCodeKhuyenMai = @MaCode, @GhiChu = N'Đơn tạo từ kịch bản kiểm thử', @MaDonHang = @MaDH OUTPUT;
    SELECT N'INSERT 4 - Đơn mới' AS Buoc, MaDonHang, SoDonHang, TongTienHang, PhiVanChuyen, TienGiam, TongThanhToan,
           MaCodeKhuyenMai, TenTrangThai, DiaChiGiaoHang
    FROM vw_DonHang WHERE MaDonHang = @MaDH;
    SELECT N'INSERT 4 - Chi tiết' AS Buoc, MaSanPham, SoLuong, DonGia, ThanhTien FROM ChiTietDonHang WHERE MaDonHang = @MaDH;
    SELECT N'INSERT 4 - Kho & giỏ' AS Buoc, @TonTruoc AS TonTruocKhiDat,
           (SELECT SoLuongTon FROM SanPham WHERE MaSanPham = @SP1) AS TonSauKhiDat,
           (SELECT COUNT(*) FROM GioHang WHERE MaTaiKhoan = @MaKH) AS SoDongGioHangConLai;

    /* UPDATE 2 - Nhân viên xử lý đơn theo luồng: Đã xác nhận -> Đang giao -> Đã giao */
    DECLARE @MaNV INT = (SELECT MaTaiKhoan FROM TaiKhoan WHERE TenDangNhap = 'nv.thuha');
    EXEC sp_CapNhatTrangThaiDonHang @MaDonHang = @MaDH, @TrangThaiMoi = 'DaXacNhan', @MaNguoiThucHien = @MaNV, @GhiChu = N'Đã gọi điện xác nhận';
    EXEC sp_CapNhatTrangThaiDonHang @MaDonHang = @MaDH, @TrangThaiMoi = 'DangGiao',  @MaNguoiThucHien = @MaNV, @GhiChu = N'Bàn giao vận chuyển';
    EXEC sp_CapNhatTrangThaiDonHang @MaDonHang = @MaDH, @TrangThaiMoi = 'DaGiao',    @MaNguoiThucHien = @MaNV, @GhiChu = N'Giao thành công';
    SELECT N'UPDATE 2 - Lịch sử đơn' AS Buoc, ls.ThoiGian, ls.TrangThaiCu, ls.TrangThaiMoi, tk.HoTen AS NguoiThucHien
    FROM LichSuDonHang ls LEFT JOIN TaiKhoan tk ON tk.MaTaiKhoan = ls.MaTaiKhoan
    WHERE ls.MaDonHang = @MaDH ORDER BY ls.MaLichSu;
    SELECT N'UPDATE 2 - Thanh toán COD sau khi giao' AS Buoc, TrangThai, TrangThaiThanhToan FROM DonHang WHERE MaDonHang = @MaDH;

    /* INSERT 5 - Khách đánh giá sản phẩm đã nhận; shop phản hồi (UPDATE 3) */
    INSERT INTO DanhGia (MaDonHang, MaSanPham, SoSao, NoiDung)
    VALUES (@MaDH, @SP1, 5, N'Tủ lạnh chạy êm, giao nhanh, lắp đặt nhiệt tình.');
    UPDATE DanhGia SET PhanHoi = N'Cảm ơn anh/chị đã ủng hộ cửa hàng!', NgayPhanHoi = SYSDATETIME()
    WHERE MaDonHang = @MaDH AND MaSanPham = @SP1;
    SELECT N'INSERT 5 - Đánh giá' AS Buoc, MaSanPham, TenSanPham, SoLuotDanhGia, DiemTrungBinh FROM vw_SanPham WHERE MaSanPham = @SP1;

    /* UPDATE 4 - Khách tự hủy đơn "Chờ xác nhận" của chính mình => kho được hoàn lại */
    DECLARE @DonCho INT, @ChuDon INT;
    SELECT TOP 1 @DonCho = dh.MaDonHang, @ChuDon = dh.MaTaiKhoan
    FROM DonHang dh JOIN TaiKhoan tk ON tk.MaTaiKhoan = dh.MaTaiKhoan
    WHERE dh.TrangThai = 'ChoXacNhan' AND tk.TrangThai = 1
    ORDER BY dh.MaDonHang DESC;
    DECLARE @SPCuaDon INT = (SELECT TOP 1 MaSanPham FROM ChiTietDonHang WHERE MaDonHang = @DonCho ORDER BY MaSanPham);
    DECLARE @TonTruocHuy INT = (SELECT SoLuongTon FROM SanPham WHERE MaSanPham = @SPCuaDon);
    EXEC sp_CapNhatTrangThaiDonHang @MaDonHang = @DonCho, @TrangThaiMoi = 'DaHuy', @MaNguoiThucHien = @ChuDon,
                                    @GhiChu = N'Tôi muốn đổi sang sản phẩm khác';
    SELECT N'UPDATE 4 - Khách hủy đơn' AS Buoc, dh.SoDonHang, dh.TrangThai, dh.TrangThaiThanhToan, dh.LyDoHuy,
           @TonTruocHuy AS TonTruocHuy, (SELECT SoLuongTon FROM SanPham WHERE MaSanPham = @SPCuaDon) AS TonSauHuy
    FROM DonHang dh WHERE dh.MaDonHang = @DonCho;

    /* UPDATE 5 - Admin đổi giá khuyến mãi; khóa tài khoản */
    UPDATE SanPham SET GiaKhuyenMai = ROUND(GiaBan * 0.85, -4), NgayCapNhat = SYSDATETIME() WHERE MaSanPham = @SP2;
    UPDATE TaiKhoan SET TrangThai = 0 WHERE MaTaiKhoan = @MaKH;
    SELECT N'UPDATE 5 - Giá & khóa TK' AS Buoc,
           (SELECT GiaKhuyenMai FROM SanPham WHERE MaSanPham = @SP2) AS GiaKhuyenMaiMoi,
           (SELECT TrangThai FROM TaiKhoan WHERE MaTaiKhoan = @MaKH) AS TrangThaiTaiKhoan;

    /* INSERT 6 - Nhập kho: tạo phiếu nhập rồi thêm dòng hàng bằng sp_NhapKho (tự cộng tồn kho) */
    INSERT INTO PhieuNhap (MaNhaCungCap, MaTaiKhoan, GhiChu) VALUES (1, @MaNV, N'Phiếu nhập kiểm thử');
    DECLARE @MaPN INT = SCOPE_IDENTITY();
    DECLARE @TonTruocNhap INT = (SELECT SoLuongTon FROM SanPham WHERE MaSanPham = @SP1);
    EXEC sp_NhapKho @MaPhieuNhap = @MaPN, @MaSanPham = @SP1, @SoLuong = 10, @GiaNhap = 5200000;
    SELECT N'INSERT 6 - Nhập kho' AS Buoc, pn.SoPhieuNhap, ct.SoLuong, ct.GiaNhap, ct.ThanhTien,
           @TonTruocNhap AS TonTruocNhap, (SELECT SoLuongTon FROM SanPham WHERE MaSanPham = @SP1) AS TonSauNhap
    FROM PhieuNhap pn JOIN ChiTietPhieuNhap ct ON ct.MaPhieuNhap = pn.MaPhieuNhap WHERE pn.MaPhieuNhap = @MaPN;

    /* INSERT 7 + DELETE 1 - Thêm loại sản phẩm mới rồi xóa (loại chưa có sản phẩm thì xóa được) */
    INSERT INTO LoaiSanPham (TenLoai, DuongDan, MoTa, ThuTuHienThi) VALUES (N'Máy hút ẩm', 'may-hut-am', N'Máy hút ẩm gia đình', 15);
    DELETE FROM LoaiSanPham WHERE DuongDan = 'may-hut-am';

    /* DELETE 2 - Xóa 1 sản phẩm khỏi giỏ của khách khác; xóa 1 địa chỉ không mặc định */
    DELETE FROM GioHang WHERE MaGioHang = (SELECT MIN(MaGioHang) FROM GioHang);
    DELETE FROM DiaChi  WHERE MaDiaChi  = (SELECT MIN(MaDiaChi) FROM DiaChi WHERE LaMacDinh = 0);

    /* DELETE 3 - "Xóa" sản phẩm đã từng bán: KHÔNG xóa vật lý (vướng khóa ngoại ChiTietDonHang),
                  mà XÓA MỀM bằng TrangThai = 0 -> ẩn khỏi website, đơn cũ vẫn tra cứu được. */
    UPDATE SanPham SET TrangThai = 0, NoiBat = 0, NgayCapNhat = SYSDATETIME() WHERE MaSanPham = @SP2;

    /* DELETE 4 - Xóa đơn kiểm thử: ON DELETE CASCADE tự xóa ChiTietDonHang, LichSuDonHang, DanhGia.
                  (Website thật không xóa đơn, chỉ hủy; lệnh này để minh họa cascade.) */
    DELETE FROM DonHang WHERE MaDonHang = @MaDH;
    SELECT N'DELETE 4 - Cascade' AS Buoc,
           (SELECT COUNT(*) FROM ChiTietDonHang WHERE MaDonHang = @MaDH) AS ChiTietConLai,
           (SELECT COUNT(*) FROM LichSuDonHang  WHERE MaDonHang = @MaDH) AS LichSuConLai,
           (SELECT COUNT(*) FROM DanhGia        WHERE MaDonHang = @MaDH) AS DanhGiaConLai;

    /* DELETE 5 - Xóa tài khoản kiểm thử (không còn đơn hàng): DiaChi, GioHang tự xóa theo cascade */
    DELETE FROM TaiKhoan WHERE MaTaiKhoan = @MaKH;
    SELECT N'DELETE 5 - Xóa tài khoản' AS Buoc, (SELECT COUNT(*) FROM DiaChi WHERE MaTaiKhoan = @MaKH) AS DiaChiConLai;

ROLLBACK TRANSACTION;   -- hoàn tác toàn bộ kịch bản, dữ liệu mẫu giữ nguyên
SELECT N'Sau ROLLBACK' AS Buoc, COUNT(*) AS TaiKhoanDemoConTonTai FROM TaiKhoan WHERE TenDangNhap = 'khachmoi.demo';
GO
-- An toàn: nếu batch trên bị dừng giữa chừng (lỗi hệ thống như thiếu bộ nhớ), transaction có thể còn mở.
-- Batch riêng này luôn chạy và hoàn tác nó, để dữ liệu mẫu không bị thay đổi.
IF @@TRANCOUNT > 0
BEGIN
    ROLLBACK TRANSACTION;
    PRINT N'Đã hoàn tác transaction còn mở của kịch bản 7.2.';
END
GO

/* --------------------------- 7.3 KIỂM THỬ LỖI (phải báo lỗi) --------------------------- */
-- E1. Đăng ký trùng tên đăng nhập
BEGIN TRY
    EXEC sp_DangKyKhachHang 'admin', 'admin.gia@gmail.com', 'AQAAAAIAAYagAAAAEdummyhashdummyhashdummyhash', N'Giả mạo', '0909000222';
END TRY
BEGIN CATCH SELECT N'E1 - Đăng ký trùng tên đăng nhập' AS KichBan, ERROR_NUMBER() AS MaLoi, ERROR_MESSAGE() AS ThongBao; END CATCH
GO
-- E2. Chèn tài khoản với email đã tồn tại (UNIQUE)
BEGIN TRY
    INSERT INTO TaiKhoan (TenDangNhap, Email, MatKhauHash, HoTen, SoDienThoai)
    VALUES ('emailtrung', 'admin@dienmaygiadung.vn', 'AQAAAAIAAYagAAAAEdummyhashdummyhashdummyhash', N'Email trùng', '0909000333');
END TRY
BEGIN CATCH SELECT N'E2 - Email đã tồn tại (UNIQUE)' AS KichBan, ERROR_NUMBER() AS MaLoi, ERROR_MESSAGE() AS ThongBao; END CATCH
GO
-- E3. Đặt hàng khi trong giỏ có sản phẩm đã hết hàng
DECLARE @KH INT, @DC INT;
SELECT TOP 1 @KH = gh.MaTaiKhoan FROM GioHang gh JOIN SanPham sp ON sp.MaSanPham = gh.MaSanPham WHERE sp.SoLuongTon < gh.SoLuong;
SELECT @DC = MaDiaChi FROM DiaChi WHERE MaTaiKhoan = @KH AND LaMacDinh = 1;
BEGIN TRY
    EXEC sp_DatHang @MaTaiKhoan = @KH, @MaDiaChi = @DC;
END TRY
BEGIN CATCH SELECT N'E3 - Đặt hàng vượt tồn kho' AS KichBan, ERROR_NUMBER() AS MaLoi, ERROR_MESSAGE() AS ThongBao; END CATCH
GO
-- E4. Dùng mã giảm giá đã hết hạn
DECLARE @KH INT, @DC INT;
SELECT TOP 1 @KH = gh.MaTaiKhoan FROM GioHang gh JOIN TaiKhoan tk ON tk.MaTaiKhoan = gh.MaTaiKhoan
WHERE tk.TrangThai = 1
  AND NOT EXISTS (SELECT 1 FROM GioHang g2 JOIN SanPham s2 ON s2.MaSanPham = g2.MaSanPham
                  WHERE g2.MaTaiKhoan = gh.MaTaiKhoan AND (s2.SoLuongTon < g2.SoLuong OR s2.TrangThai = 0))
ORDER BY gh.MaTaiKhoan;
SELECT @DC = MaDiaChi FROM DiaChi WHERE MaTaiKhoan = @KH AND LaMacDinh = 1;
BEGIN TRY
    EXEC sp_DatHang @MaTaiKhoan = @KH, @MaDiaChi = @DC, @MaCodeKhuyenMai = 'BLACKFRIDAY25';
END TRY
BEGIN CATCH SELECT N'E4 - Mã giảm giá hết hạn' AS KichBan, ERROR_NUMBER() AS MaLoi, ERROR_MESSAGE() AS ThongBao; END CATCH
GO
-- E5. Khách hàng cố hủy đơn đang giao
DECLARE @Don INT, @Chu INT;
SELECT TOP 1 @Don = dh.MaDonHang, @Chu = dh.MaTaiKhoan
FROM DonHang dh JOIN TaiKhoan tk ON tk.MaTaiKhoan = dh.MaTaiKhoan
WHERE dh.TrangThai = 'DangGiao' AND tk.TrangThai = 1;
BEGIN TRY
    EXEC sp_CapNhatTrangThaiDonHang @Don, 'DaHuy', @Chu, N'Không muốn nhận nữa';
END TRY
BEGIN CATCH SELECT N'E5 - Khách hủy đơn đang giao' AS KichBan, ERROR_NUMBER() AS MaLoi, ERROR_MESSAGE() AS ThongBao; END CATCH
GO
-- E6. Chuyển trạng thái ngược luồng (Đã giao -> Đang giao)
DECLARE @Don INT = (SELECT TOP 1 MaDonHang FROM DonHang WHERE TrangThai = 'DaGiao' ORDER BY MaDonHang);
DECLARE @NV INT = (SELECT MaTaiKhoan FROM TaiKhoan WHERE TenDangNhap = 'nv.thuha');
BEGIN TRY
    EXEC sp_CapNhatTrangThaiDonHang @Don, 'DangGiao', @NV, NULL;
END TRY
BEGIN CATCH SELECT N'E6 - Chuyển trạng thái sai luồng' AS KichBan, ERROR_NUMBER() AS MaLoi, ERROR_MESSAGE() AS ThongBao; END CATCH
GO
-- E7. Giá khuyến mãi lớn hơn giá bán (CHECK)
BEGIN TRY
    UPDATE SanPham SET GiaKhuyenMai = GiaBan + 1000 WHERE MaSanPham = 1;
END TRY
BEGIN CATCH SELECT N'E7 - Giá KM >= giá bán (CHECK)' AS KichBan, ERROR_NUMBER() AS MaLoi, ERROR_MESSAGE() AS ThongBao; END CATCH
GO
-- E8. Xóa vật lý sản phẩm đã có trong đơn hàng (FOREIGN KEY)
BEGIN TRY
    DELETE FROM SanPham WHERE MaSanPham = (SELECT TOP 1 MaSanPham FROM ChiTietDonHang ORDER BY MaSanPham);
END TRY
BEGIN CATCH SELECT N'E8 - Xóa sản phẩm đã bán (FK)' AS KichBan, ERROR_NUMBER() AS MaLoi, ERROR_MESSAGE() AS ThongBao; END CATCH
GO
-- E9. Đánh giá sản phẩm KHÔNG có trong đơn (FK ghép tới ChiTietDonHang)
BEGIN TRY
    INSERT INTO DanhGia (MaDonHang, MaSanPham, SoSao, NoiDung)
    SELECT TOP 1 dh.MaDonHang, sp.MaSanPham, 5, N'Đánh giá ảo'
    FROM DonHang dh CROSS JOIN SanPham sp
    WHERE NOT EXISTS (SELECT 1 FROM ChiTietDonHang ct WHERE ct.MaDonHang = dh.MaDonHang AND ct.MaSanPham = sp.MaSanPham)
    ORDER BY dh.MaDonHang, sp.MaSanPham;
END TRY
BEGIN CATCH SELECT N'E9 - Đánh giá SP chưa mua (FK)' AS KichBan, ERROR_NUMBER() AS MaLoi, ERROR_MESSAGE() AS ThongBao; END CATCH
GO
-- E10. Số điện thoại sai định dạng (CHECK)
BEGIN TRY
    UPDATE TaiKhoan SET SoDienThoai = '12345' WHERE TenDangNhap = 'admin';
END TRY
BEGIN CATCH SELECT N'E10 - SĐT sai định dạng (CHECK)' AS KichBan, ERROR_NUMBER() AS MaLoi, ERROR_MESSAGE() AS ThongBao; END CATCH
GO

/* =====================================================================================
   PHẦN 8. TRUY VẤN THỐNG KÊ - BÁO CÁO (trang Admin Dashboard)
   Quy ước: DOANH THU chỉ tính đơn ĐÃ GIAO (TrangThai = 'DaGiao').
            Doanh thu đơn = TongThanhToan (đã trừ giảm giá, cộng phí vận chuyển).
            Doanh thu theo sản phẩm/loại/thương hiệu = ThanhTien từng dòng (trước giảm giá đơn).
===================================================================================== */

-- 8.1 TOP 10 SẢN PHẨM BÁN CHẠY
SELECT TOP 10
       sp.MaSanPham, sp.TenSanPham, l.TenLoai, th.TenThuongHieu,
       SUM(ct.SoLuong)              AS SoLuongBan,
       COUNT(DISTINCT ct.MaDonHang) AS SoDonHang,
       SUM(ct.ThanhTien)            AS DoanhThu,
       sp.SoLuongTon                AS TonKhoHienTai
FROM ChiTietDonHang ct
JOIN DonHang dh     ON dh.MaDonHang = ct.MaDonHang
JOIN SanPham sp     ON sp.MaSanPham = ct.MaSanPham
JOIN LoaiSanPham l  ON l.MaLoai = sp.MaLoai
JOIN ThuongHieu th  ON th.MaThuongHieu = sp.MaThuongHieu
WHERE dh.TrangThai = 'DaGiao'
GROUP BY sp.MaSanPham, sp.TenSanPham, l.TenLoai, th.TenThuongHieu, sp.SoLuongTon
ORDER BY SoLuongBan DESC, DoanhThu DESC;
GO

-- 8.2 DOANH THU THEO THÁNG (12 tháng gần nhất có dữ liệu, tháng không có đơn vẫn hiện 0) + tăng trưởng
DECLARE @ThangCuoi DATE = (SELECT DATEFROMPARTS(YEAR(MAX(NgayDat)), MONTH(MAX(NgayDat)), 1) FROM DonHang);
WITH DanhSachThang AS (
    SELECT DATEADD(MONTH, -11, @ThangCuoi) AS DauThang
    UNION ALL
    SELECT DATEADD(MONTH, 1, DauThang) FROM DanhSachThang WHERE DauThang < @ThangCuoi
),
DoanhThuThang AS (
    SELECT t.DauThang,
           COUNT(dh.MaDonHang)               AS SoDonDaGiao,
           ISNULL(SUM(dh.TongTienHang), 0)   AS TienHang,
           ISNULL(SUM(dh.TienGiam), 0)       AS TienGiam,
           ISNULL(SUM(dh.PhiVanChuyen), 0)   AS PhiVanChuyen,
           ISNULL(SUM(dh.TongThanhToan), 0)  AS DoanhThu
    FROM DanhSachThang t
    LEFT JOIN DonHang dh ON dh.TrangThai = 'DaGiao'
                        AND dh.NgayDat >= t.DauThang AND dh.NgayDat < DATEADD(MONTH, 1, t.DauThang)
    GROUP BY t.DauThang
)
SELECT FORMAT(DauThang, 'MM/yyyy') AS Thang, SoDonDaGiao, TienHang, TienGiam, PhiVanChuyen, DoanhThu,
       CASE WHEN LAG(DoanhThu) OVER (ORDER BY DauThang) > 0
            THEN CAST((DoanhThu - LAG(DoanhThu) OVER (ORDER BY DauThang)) * 100.0
                      / LAG(DoanhThu) OVER (ORDER BY DauThang) AS DECIMAL(6,1)) END AS TangTruongPhanTram
FROM DoanhThuThang
ORDER BY DauThang;
GO
-- Hoặc gọi stored procedure cho 1 năm cụ thể:
EXEC sp_ThongKeDoanhThuTheoThang @Nam = 2026;
GO

-- 8.3 SỐ LƯỢNG HÀNG TỒN KHO (từng sản phẩm đang kinh doanh) + giá trị tồn theo giá vốn bình quân
WITH GiaVon AS (
    SELECT MaSanPham, SUM(ThanhTien) / SUM(SoLuong) AS GiaVonBinhQuan
    FROM ChiTietPhieuNhap GROUP BY MaSanPham
)
SELECT sp.MaSanPham, sp.MaSKU, sp.TenSanPham, l.TenLoai, sp.SoLuongTon,
       CASE WHEN sp.SoLuongTon = 0 THEN N'Hết hàng'
            WHEN sp.SoLuongTon <= 5 THEN N'Sắp hết - cần nhập thêm'
            ELSE N'Còn hàng' END                           AS TinhTrangKho,
       CAST(gv.GiaVonBinhQuan AS DECIMAL(18,0))            AS GiaVonBinhQuan,
       CAST(sp.SoLuongTon * gv.GiaVonBinhQuan AS DECIMAL(18,0)) AS GiaTriTonKho
FROM SanPham sp
JOIN LoaiSanPham l ON l.MaLoai = sp.MaLoai
LEFT JOIN GiaVon gv ON gv.MaSanPham = sp.MaSanPham
WHERE sp.TrangThai = 1
ORDER BY sp.SoLuongTon ASC, sp.TenSanPham;
GO

-- 8.3b Tồn kho tổng hợp theo loại sản phẩm
WITH GiaVon AS (
    SELECT MaSanPham, SUM(ThanhTien) / SUM(SoLuong) AS GiaVonBinhQuan
    FROM ChiTietPhieuNhap GROUP BY MaSanPham
)
SELECT l.TenLoai,
       COUNT(sp.MaSanPham)                                       AS SoSanPham,
       SUM(sp.SoLuongTon)                                        AS TongTonKho,
       SUM(CASE WHEN sp.SoLuongTon = 0 THEN 1 ELSE 0 END)        AS SoSPHetHang,
       SUM(CASE WHEN sp.SoLuongTon BETWEEN 1 AND 5 THEN 1 ELSE 0 END) AS SoSPSapHet,
       CAST(SUM(sp.SoLuongTon * ISNULL(gv.GiaVonBinhQuan, 0)) AS DECIMAL(18,0)) AS GiaTriTonKho
FROM LoaiSanPham l
LEFT JOIN SanPham sp ON sp.MaLoai = l.MaLoai AND sp.TrangThai = 1
LEFT JOIN GiaVon gv  ON gv.MaSanPham = sp.MaSanPham
GROUP BY l.MaLoai, l.TenLoai, l.ThuTuHienThi
ORDER BY l.ThuTuHienThi;
GO

-- 8.4 ĐƠN HÀNG THEO TRẠNG THÁI (số đơn, tỷ lệ %, tổng giá trị)
SELECT dh.TrangThai,
       CASE dh.TrangThai WHEN 'ChoXacNhan' THEN N'Chờ xác nhận' WHEN 'DaXacNhan' THEN N'Đã xác nhận'
                         WHEN 'DangGiao' THEN N'Đang giao' WHEN 'DaGiao' THEN N'Đã giao' WHEN 'DaHuy' THEN N'Đã hủy' END AS TenTrangThai,
       COUNT(*)                                                 AS SoDon,
       CAST(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER () AS DECIMAL(5,1)) AS TyLePhanTram,
       SUM(dh.TongThanhToan)                                    AS TongGiaTri
FROM DonHang dh
GROUP BY dh.TrangThai
ORDER BY CASE dh.TrangThai WHEN 'ChoXacNhan' THEN 1 WHEN 'DaXacNhan' THEN 2 WHEN 'DangGiao' THEN 3 WHEN 'DaGiao' THEN 4 ELSE 5 END;
GO

-- 8.4b Đơn hàng theo phương thức thanh toán
SELECT PhuongThucThanhToan, COUNT(*) AS SoDon,
       SUM(CASE WHEN TrangThai = 'DaHuy' THEN 1 ELSE 0 END) AS SoDonHuy,
       SUM(CASE WHEN TrangThai = 'DaGiao' THEN TongThanhToan ELSE 0 END) AS DoanhThu
FROM DonHang GROUP BY PhuongThucThanhToan ORDER BY SoDon DESC;
GO

-- 8.5 DOANH THU THEO LOẠI SẢN PHẨM và THEO THƯƠNG HIỆU (tỷ trọng %)
SELECT l.TenLoai, SUM(ct.SoLuong) AS SoLuongBan, SUM(ct.ThanhTien) AS DoanhThu,
       CAST(SUM(ct.ThanhTien) * 100.0 / SUM(SUM(ct.ThanhTien)) OVER () AS DECIMAL(5,1)) AS TyTrongPhanTram
FROM ChiTietDonHang ct
JOIN DonHang dh    ON dh.MaDonHang = ct.MaDonHang AND dh.TrangThai = 'DaGiao'
JOIN SanPham sp    ON sp.MaSanPham = ct.MaSanPham
JOIN LoaiSanPham l ON l.MaLoai = sp.MaLoai
GROUP BY l.TenLoai
ORDER BY DoanhThu DESC;

SELECT th.TenThuongHieu, SUM(ct.SoLuong) AS SoLuongBan, SUM(ct.ThanhTien) AS DoanhThu,
       CAST(SUM(ct.ThanhTien) * 100.0 / SUM(SUM(ct.ThanhTien)) OVER () AS DECIMAL(5,1)) AS TyTrongPhanTram
FROM ChiTietDonHang ct
JOIN DonHang dh   ON dh.MaDonHang = ct.MaDonHang AND dh.TrangThai = 'DaGiao'
JOIN SanPham sp   ON sp.MaSanPham = ct.MaSanPham
JOIN ThuongHieu th ON th.MaThuongHieu = sp.MaThuongHieu
GROUP BY th.TenThuongHieu
ORDER BY DoanhThu DESC;
GO

-- 8.6 TOP 10 KHÁCH HÀNG CHI TIÊU NHIỀU NHẤT
SELECT TOP 10 tk.MaTaiKhoan, tk.HoTen, tk.Email, tk.SoDienThoai,
       COUNT(*)               AS SoDonDaGiao,
       SUM(dh.TongThanhToan)  AS TongChiTieu,
       MAX(dh.NgayDat)        AS LanMuaGanNhat
FROM DonHang dh JOIN TaiKhoan tk ON tk.MaTaiKhoan = dh.MaTaiKhoan
WHERE dh.TrangThai = 'DaGiao'
GROUP BY tk.MaTaiKhoan, tk.HoTen, tk.Email, tk.SoDienThoai
ORDER BY TongChiTieu DESC;
GO

-- 8.7 LỢI NHUẬN GỘP ƯỚC TÍNH THEO THÁNG = doanh thu hàng - giảm giá - giá vốn (giá nhập bình quân)
WITH GiaVon AS (
    SELECT MaSanPham, SUM(ThanhTien) * 1.0 / SUM(SoLuong) AS GiaVonBinhQuan
    FROM ChiTietPhieuNhap GROUP BY MaSanPham
),
TheoDon AS (
    SELECT dh.MaDonHang, DATEFROMPARTS(YEAR(dh.NgayDat), MONTH(dh.NgayDat), 1) AS DauThang,
           dh.TongTienHang, dh.TienGiam,
           (SELECT SUM(ct.SoLuong * gv.GiaVonBinhQuan) FROM ChiTietDonHang ct
            JOIN GiaVon gv ON gv.MaSanPham = ct.MaSanPham WHERE ct.MaDonHang = dh.MaDonHang) AS GiaVon
    FROM DonHang dh WHERE dh.TrangThai = 'DaGiao'
)
SELECT FORMAT(DauThang, 'MM/yyyy') AS Thang,
       SUM(TongTienHang) AS TienHang, SUM(TienGiam) AS TienGiam,
       CAST(SUM(GiaVon) AS DECIMAL(18,0)) AS GiaVon,
       CAST(SUM(TongTienHang - TienGiam - GiaVon) AS DECIMAL(18,0)) AS LoiNhuanGop,
       CAST(SUM(TongTienHang - TienGiam - GiaVon) * 100.0 / NULLIF(SUM(TongTienHang - TienGiam), 0) AS DECIMAL(5,1)) AS BienLoiNhuanPhanTram
FROM TheoDon
GROUP BY DauThang
ORDER BY DauThang;
GO

-- 8.8 ĐÁNH GIÁ SẢN PHẨM: sản phẩm được đánh giá cao (>= 3 lượt) và phân bố số sao
SELECT TOP 10 sp.MaSanPham, sp.TenSanPham,
       COUNT(*) AS SoLuotDanhGia,
       CAST(AVG(CAST(dg.SoSao AS DECIMAL(4,2))) AS DECIMAL(3,1)) AS DiemTrungBinh,
       SUM(CASE WHEN dg.SoSao = 5 THEN 1 ELSE 0 END) AS SoDanhGia5Sao
FROM DanhGia dg JOIN SanPham sp ON sp.MaSanPham = dg.MaSanPham
WHERE dg.TrangThai = 1
GROUP BY sp.MaSanPham, sp.TenSanPham
HAVING COUNT(*) >= 3
ORDER BY DiemTrungBinh DESC, SoLuotDanhGia DESC;

SELECT SoSao, COUNT(*) AS SoLuot, CAST(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER () AS DECIMAL(5,1)) AS TyLePhanTram
FROM DanhGia WHERE TrangThai = 1 GROUP BY SoSao ORDER BY SoSao DESC;
GO

-- 8.9 HIỆU QUẢ MÃ KHUYẾN MÃI
SELECT km.MaCode, km.TenKhuyenMai, km.SoLuong, km.DaSuDung, km.SoLuong - km.DaSuDung AS ConLai,
       ISNULL(SUM(CASE WHEN dh.TrangThai = 'DaGiao' THEN dh.TienGiam ELSE 0 END), 0) AS TongTienDaGiam,
       ISNULL(SUM(CASE WHEN dh.TrangThai = 'DaGiao' THEN dh.TongThanhToan ELSE 0 END), 0) AS DoanhThuDonCoMa,
       CASE WHEN km.TrangThai = 0 THEN N'Tạm khóa'
            WHEN SYSDATETIME() < km.NgayBatDau THEN N'Chưa bắt đầu'
            WHEN SYSDATETIME() > km.NgayKetThuc THEN N'Đã hết hạn'
            WHEN km.DaSuDung >= km.SoLuong THEN N'Hết lượt'
            ELSE N'Đang áp dụng' END AS TinhTrang
FROM KhuyenMai km
LEFT JOIN DonHang dh ON dh.MaKhuyenMai = km.MaKhuyenMai
GROUP BY km.MaKhuyenMai, km.MaCode, km.TenKhuyenMai, km.SoLuong, km.DaSuDung, km.TrangThai, km.NgayBatDau, km.NgayKetThuc
ORDER BY km.DaSuDung DESC;
GO

-- 8.10 SẢN PHẨM TỒN ĐỌNG: còn hàng nhưng không bán được trong 90 ngày gần nhất (tính đến đơn mới nhất)
DECLARE @MocThoiGian DATETIME2(0) = (SELECT DATEADD(DAY, -90, MAX(NgayDat)) FROM DonHang);
SELECT sp.MaSanPham, sp.TenSanPham, sp.SoLuongTon,
       (SELECT MAX(dh.NgayDat) FROM ChiTietDonHang ct JOIN DonHang dh ON dh.MaDonHang = ct.MaDonHang
        WHERE ct.MaSanPham = sp.MaSanPham AND dh.TrangThai <> 'DaHuy') AS LanBanGanNhat
FROM SanPham sp
WHERE sp.TrangThai = 1 AND sp.SoLuongTon > 0
  AND NOT EXISTS (SELECT 1 FROM ChiTietDonHang ct JOIN DonHang dh ON dh.MaDonHang = ct.MaDonHang
                  WHERE ct.MaSanPham = sp.MaSanPham AND dh.TrangThai <> 'DaHuy' AND dh.NgayDat >= @MocThoiGian)
ORDER BY sp.SoLuongTon DESC;
GO

-- 8.11 KPI TỔNG QUAN CHO DASHBOARD (1 dòng)
SELECT
    (SELECT SUM(TongThanhToan) FROM DonHang WHERE TrangThai = 'DaGiao')                         AS TongDoanhThu,
    (SELECT COUNT(*) FROM DonHang)                                                              AS TongSoDon,
    (SELECT COUNT(*) FROM DonHang WHERE TrangThai IN ('ChoXacNhan', 'DaXacNhan', 'DangGiao'))   AS DonDangXuLy,
    (SELECT CAST(AVG(TongThanhToan) AS DECIMAL(18,0)) FROM DonHang WHERE TrangThai = 'DaGiao')  AS GiaTriTrungBinhDon,
    (SELECT CAST(SUM(CASE WHEN TrangThai = 'DaHuy' THEN 1 ELSE 0 END) * 100.0 / COUNT(*) AS DECIMAL(5,1)) FROM DonHang) AS TyLeHuyPhanTram,
    (SELECT COUNT(*) FROM TaiKhoan WHERE MaVaiTro = 3 AND TrangThai = 1)                       AS SoKhachHangHoatDong,
    (SELECT COUNT(*) FROM SanPham WHERE TrangThai = 1)                                          AS SoSanPhamDangBan,
    (SELECT COUNT(*) FROM SanPham WHERE TrangThai = 1 AND SoLuongTon = 0)                       AS SoSanPhamHetHang,
    (SELECT COUNT(*) FROM SanPham WHERE TrangThai = 1 AND SoLuongTon BETWEEN 1 AND 5)           AS SoSanPhamSapHet;
GO

IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
PRINT N'HOÀN TẤT: đã chạy xong kiểm thử và thống kê. Dữ liệu mẫu không bị thay đổi.';
GO
