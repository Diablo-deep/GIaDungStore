using Microsoft.EntityFrameworkCore;
using QuanLyDienGiaDung.Models;

namespace QuanLyDienGiaDung.Data;

public class ApplicationDbContext : DbContext
{
    public ApplicationDbContext(DbContextOptions<ApplicationDbContext> options) : base(options)
    {
    }

    public DbSet<VaiTro> VaiTro => Set<VaiTro>();
    public DbSet<TaiKhoan> TaiKhoan => Set<TaiKhoan>();
    public DbSet<LoaiSanPham> LoaiSanPham => Set<LoaiSanPham>();
    public DbSet<ThuongHieu> ThuongHieu => Set<ThuongHieu>();
    public DbSet<SanPham> SanPham => Set<SanPham>();
    public DbSet<HinhAnhSanPham> HinhAnhSanPham => Set<HinhAnhSanPham>();
    public DbSet<DonHang> DonHang => Set<DonHang>();
    public DbSet<GioHang> GioHang => Set<GioHang>();

    protected override void OnModelCreating(ModelBuilder modelBuilder)
    {
        base.OnModelCreating(modelBuilder);

        modelBuilder.Entity<TaiKhoan>()
            .HasOne(t => t.VaiTro).WithMany().HasForeignKey(t => t.MaVaiTro)
            .OnDelete(DeleteBehavior.Restrict);

        modelBuilder.Entity<SanPham>(e =>
        {
            e.HasOne(p => p.Loai).WithMany().HasForeignKey(p => p.MaLoai)
                .OnDelete(DeleteBehavior.Restrict);
            e.HasOne(p => p.ThuongHieu).WithMany().HasForeignKey(p => p.MaThuongHieu)
                .OnDelete(DeleteBehavior.Restrict);
            e.HasMany(p => p.HinhAnh).WithOne().HasForeignKey(h => h.MaSanPham)
                .OnDelete(DeleteBehavior.Cascade);
        });

        modelBuilder.Entity<GioHang>()
            .HasOne(g => g.SanPham).WithMany().HasForeignKey(g => g.MaSanPham)
            .OnDelete(DeleteBehavior.Cascade);

        modelBuilder.Entity<DonHang>()
            .HasOne(d => d.TaiKhoan).WithMany().HasForeignKey(d => d.MaTaiKhoan)
            .OnDelete(DeleteBehavior.Restrict);
    }
}
