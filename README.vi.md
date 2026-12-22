# Widget Layout

[English](README.md) | [日本語](README.ja.md) | [Tiếng Việt](README.vi.md)

Ứng dụng SwiftUI cho phép bố trí widget trên canvas hình vuông thích ứng với màn hình. Kéo màu từ bảng màu để lấp đầy, chia và phân bổ lại bố cục. Ứng dụng hỗ trợ iOS 17 trở lên.

[Xem video thao tác thực tế (MP4)](docs/demo.mp4). Đoạn video dài 16.5 giây được cắt từ bản ghi UI test native.

## Tính năng

- Xem trước bố cục trong khi kéo, hủy thay đổi khi thả bên ngoài, chia đều các vùng lồng nhau và sử dụng lại màu.
- Nhấn giữ một tiện ích đã đặt để hiện nút xóa trên mọi tiện ích. Chạm X để xóa, hoặc chạm thân tiện ích hay nền để thoát chế độ xóa.
- Canvas thích ứng, nút chọn màu 50 pt và phân trang khi bảng có nhiều màu.
- Hỗ trợ tiếng Anh, tiếng Việt và tiếng Nhật, nhãn hỗ trợ khả năng tiếp cận, Dynamic Type và Reduce Motion.

## Kiến trúc

Ứng dụng sử dụng MVVM và ba target dynamic framework native của Xcode. Domain quản lý mô hình bố cục thuần và lịch sử, Configuration định nghĩa bảng màu, còn Presentation xử lý hình học, trạng thái và hiển thị SwiftUI.

```text
WidgetLayout -> WidgetPresentation
WidgetLayout -> WidgetConfiguration
WidgetLayout -> WidgetDomain
WidgetPresentation -> WidgetConfiguration
WidgetPresentation -> WidgetDomain
WidgetConfiguration -> WidgetDomain
```

Xem [thiết kế bố cục](docs/design.md) để biết chi tiết về mô hình, thuật toán, thao tác và hướng mở rộng.

## Chạy ứng dụng và kiểm thử

Sử dụng macOS đã cài Xcode và simulator iOS 17 trở lên. Quá trình kiểm chứng local sử dụng Xcode 27.2. Ứng dụng không có thư viện Swift bên thứ ba. Bản triển khai đầy đủ nằm trên nhánh `develop`.

```sh
git clone --branch develop https://github.com/manhnhhdvn/ios-codingtest.git
cd ios-codingtest
xcrun simctl list devices available
SIMULATOR_ID="<simulator UUID>"

xcodebuild build -project WidgetLayout.xcodeproj -scheme WidgetLayout \
  -configuration Debug \
  -destination "platform=iOS Simulator,id=$SIMULATOR_ID" \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO

xcodebuild test -project WidgetLayout.xcodeproj -scheme WidgetLayout \
  -configuration Debug \
  -destination "platform=iOS Simulator,id=$SIMULATOR_ID" \
  -parallel-testing-enabled NO \
  -only-testing:WidgetDomainTests \
  -only-testing:WidgetConfigurationTests \
  -only-testing:WidgetPresentationTests \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO

xcodebuild test -project WidgetLayout.xcodeproj -scheme WidgetLayout \
  -configuration Debug \
  -destination "platform=iOS Simulator,id=$SIMULATOR_ID" \
  -parallel-testing-enabled NO
```

Lệnh có bộ lọc chạy 47 unit test của framework với ứng dụng làm host. Scheme dùng chung `WidgetLayout` đầy đủ chạy cả 55 test native (47 unit và 8 UI). Cả hai lượt kiểm chứng local đều thành công trên simulator iPhone 15, iOS 17.4.

## CI và archive

- [Workflow CI](.github/workflows/ci.yml) chạy unit test framework và build ứng dụng Debug simulator khi mở PR từ `develop` vào `main` trong cùng repository.
- [Workflow archive](.github/workflows/archive.yml) build và xác thực unsigned iOS Release archive dành cho thiết bị sau khi PR đó được merge, sau đó lưu artifact đã nén trong một ngày.

Các thao tác tương đương trên máy local đã thành công. Việc chạy workflow trên GitHub, upload artifact và tích hợp cuối cùng vào `main` vẫn đang được tạm hoãn. Xem [hướng dẫn CI và archive](docs/ci.md) và [mock Secrets Manager offline](tools/mock-secrets/README.md) tùy chọn.
