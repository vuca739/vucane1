# Phim Legacy (iOS 12+)

App xem phim UIKit thuần (không SwiftUI) chạy iOS 12 trở lên, iPhone + iPad.

- Nguồn phim: API phim.nguonc.com (sửa ở tab Cài đặt)
- Tab: Trang chủ (hàng poster cuộn ngang + lọc Thể loại/Quốc gia/Năm/Ngôn ngữ + tìm kiếm), Truyền hình (M3U do bạn tự dán), Theo dõi (yêu thích + lịch sử), Cài đặt
- Chi tiết phim: chọn server, lưới tập, phát HLS bằng AVPlayer (không có m3u8 thì mở embed bằng WKWebView)

## Cách build KHÔNG cần Mac (GitHub Actions)
1. Tạo repo GitHub mới, upload toàn bộ thư mục này (nhớ cả thư mục `.github`).
2. Vào tab Actions -> "Build IPA" -> Run workflow (hoặc push là tự chạy).
3. Tải artifact `PhimLegacy-ipa` -> giải nén ra `PhimLegacy.ipa` (chưa ký).
4. Cài lên máy: Sideloadly / AltStore (ký bằng Apple ID), hoặc TrollStore nếu máy hỗ trợ.

## Cách build có Mac
```
brew install xcodegen
xcodegen generate
open PhimLegacy.xcodeproj
```
Chọn thiết bị -> Signing & Capabilities chọn Team của bạn -> Run.

## Chỉnh sửa
- Hàng ở trang chủ và bộ lọc: `Sources/HomeViewController.swift`
- Slug phim-le / phim-bo / hoat-hinh và danh sách thể loại/quốc gia là suy đoán từ tài liệu API, kiểm tra lại bằng "Thử ngay" trên trang tài liệu.
