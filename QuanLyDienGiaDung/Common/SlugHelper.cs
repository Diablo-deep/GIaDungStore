using System.Globalization;
using System.Text;
using System.Text.RegularExpressions;

namespace QuanLyDienGiaDung.Common;

/// <summary>Tạo slug không dấu cho URL. Kết quả luôn khớp CK_*_DuongDan: chỉ gồm a-z, 0-9 và dấu '-'.</summary>
public static class SlugHelper
{
    public static readonly Regex HopLe = new("^[a-z0-9]+(-[a-z0-9]+)*$", RegexOptions.Compiled);

    public static string Tao(string? text)
    {
        if (string.IsNullOrWhiteSpace(text)) return "";

        var formD = text.Trim().Replace('đ', 'd').Replace('Đ', 'D').Normalize(NormalizationForm.FormD);
        var sb = new StringBuilder(formD.Length);
        foreach (var c in formD)
        {
            if (CharUnicodeInfo.GetUnicodeCategory(c) != UnicodeCategory.NonSpacingMark)
                sb.Append(c);
        }

        var slug = Regex.Replace(sb.ToString().ToLowerInvariant(), "[^a-z0-9]+", "-");
        return slug.Trim('-');
    }
}
