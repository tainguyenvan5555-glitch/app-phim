# KKPhim (iOS 12+, arm64)

App xem phim nhẹ: UIKit thuần, không thư viện ngoài, phát HLS bằng trình phát hệ thống (giải mã phần cứng).

## Build IPA bằng GitHub Actions
1. Tạo repo mới trên GitHub, upload toàn bộ nội dung thư mục này (nhớ cả thư mục `.github`).
2. Vào tab **Actions** → **Build IPA** → **Run workflow**.
3. Chạy xong, mở lần chạy đó, kéo xuống **Artifacts** → tải `KKPhim-ipa`.
4. Nếu lỗi: tải artifact `build-log` (hoặc chụp phần đỏ) gửi lại để sửa.

## Cài lên máy
- Máy đã jailbreak: cài AppSync Unified, rồi cài IPA bằng Filza / 3uTools / iFunBox.
- Máy chưa jailbreak: Sideloadly hoặc AltStore (ký bằng Apple ID, hết hạn sau 7 ngày).

## Chỉnh endpoint
Mọi địa chỉ nằm ở đầu `Sources/API.swift`.
