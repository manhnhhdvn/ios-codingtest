# Widget Layout

[English](README.md) | [日本語](README.ja.md) | [Tiếng Việt](README.vi.md)

Ứng dụng SwiftUI thử nghiệm (PoC) cho phép bố trí tiện ích (widget) trên canvas thích ứng với kích thước màn hình, hỗ trợ iOS 17 trở lên. Kéo một màu từ bảng màu phía dưới vào hình vuông ở giữa để tạo widget. Widget đầu tiên lấp đầy canvas. Các lần thả tiếp theo sẽ chia hoặc phân bổ lại không gian khả dụng. Có thể xem trước thay đổi bố cục trong khi kéo và sử dụng cùng một màu nhiều lần.

[Xem video thao tác thực tế (MP4)](docs/demo.mp4). Video là một đoạn liên tục được cắt từ bản ghi UI test native, thể hiện hình xem trước có màu đặc mở rộng, hủy bố cục xem trước khi thả bên ngoài, thay đổi kích thước phần tử cùng cấp và bố cục cuối gồm sáu widget với màu xanh được dùng hai lần.

## Chạy ứng dụng và kiểm thử

Bản triển khai đầy đủ hiện nằm trên nhánh `develop`, trong khi việc tích hợp vào `main` đang được tạm hoãn. Sử dụng macOS có Xcode và runtime của simulator iOS 17 trở lên. Swift package khai báo Swift tools 5.9. Ứng dụng và các bài kiểm thử native sử dụng SDK của Apple cùng các sản phẩm Swift package trong repository, không có thư viện Swift bên thứ ba. Quá trình kiểm chứng trên máy local sử dụng Xcode 27.2.

```sh
git clone --branch develop https://github.com/manhnhhdvn/ios-codingtest.git
cd ios-codingtest
```

Mở `WidgetLayout.xcodeproj` trong Xcode, chọn scheme dùng chung `WidgetLayout` và một simulator iPhone hoặc iPad. Dùng Cmd+R để chạy ứng dụng và Cmd+U để chạy UI test native.

Tại thư mục gốc của repository, liệt kê các simulator khả dụng và điền UUID của một simulator iOS phù hợp. Các lệnh dưới đây lần lượt build ứng dụng Debug, chạy toàn bộ unit test của các module và chạy UI test của ứng dụng thành những thao tác riêng biệt.

```sh
xcrun simctl list devices available
SIMULATOR_ID="<simulator UUID>"

xcodebuild build -project WidgetLayout.xcodeproj -scheme WidgetLayout \
  -configuration Debug \
  -destination "platform=iOS Simulator,id=$SIMULATOR_ID" \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO

(
  cd WidgetModules
  xcodebuild test -scheme WidgetModules-Package \
    -destination "platform=iOS Simulator,id=$SIMULATOR_ID" \
    -parallel-testing-enabled NO
)

xcodebuild test -project WidgetLayout.xcodeproj -scheme WidgetLayout \
  -configuration Debug \
  -destination "platform=iOS Simulator,id=$SIMULATOR_ID" \
  -parallel-testing-enabled NO
```

Scheme của package chạy 36 unit test thuộc ba module. Scheme của ứng dụng chạy 5 XCUITest. Cả hai scheme đều sử dụng simulator iOS native.

## Kiến trúc

Cách tiếp cận Model-View đủ cho thiết kế một màn hình ban đầu, nhưng việc đặt bố cục, trạng thái thao tác kéo, phép tính hình học của bảng màu và logic hiển thị trong View khiến các trách nhiệm này khó được kiểm thử độc lập. MVVM giữ nguyên mô hình bố cục thuần và chuyển việc quản lý trạng thái của tính năng sang một ViewModel có thể quan sát. Các target Swift Package Manager cục bộ xác lập ranh giới phụ thuộc giữa các module và cho phép chạy unit test mà không cần target ứng dụng.

| Module hoặc target | Trách nhiệm |
| --- | --- |
| `WidgetLayout` (app) | Vòng đời ứng dụng và khởi tạo tính năng với cấu hình bảng màu. |
| `WidgetDomain` | Các giá trị widget bất biến, cây phân vùng, phép thả và tính frame thuần, lịch sử trong bộ nhớ. |
| `WidgetConfiguration` | Danh sách mục màu có thứ tự, ID màu ổn định, khóa bản địa hóa và tên mặc định. |
| `WidgetPresentation` | Hình học canvas, một ViewModel có thể quan sát để xử lý bố cục và ý định kéo, các thành phần SwiftUI và tài nguyên bản địa hóa. |

Manifest [WidgetModules/Package.swift](WidgetModules/Package.swift) định nghĩa ba sản phẩm thư viện. Hướng phụ thuộc được khai báo rõ ràng.

```text
WidgetLayout -> WidgetPresentation
WidgetLayout -> WidgetConfiguration
WidgetLayout -> WidgetDomain
WidgetPresentation -> WidgetConfiguration
WidgetPresentation -> WidgetDomain
WidgetConfiguration -> WidgetDomain
```

Ứng dụng import `WidgetDomain` để tạo các giá trị màu tùy chỉnh trong UI test của bản Debug. Bản thân Domain chỉ phụ thuộc vào các framework hệ thống. Presentation truy cập các API công khai về giá trị và thao tác của Domain. Cấu trúc phân vùng, phiên thao tác kéo, hình học và chi tiết hiển thị được giữ bên trong những module có trách nhiệm tương ứng. `WidgetCanvasView(configuration:)` là điểm truy cập công khai của tính năng.

Việc dùng một module ứng dụng duy nhất đơn giản hơn khi thiết lập, nhưng package cục bộ tạo ranh giới giữa các tầng ngay tại thời điểm biên dịch cùng các bài kiểm thử riêng. Kiến trúc Clean Architecture đầy đủ với repository, các đối tượng use case riêng biệt và dependency injection container có thể hữu ích đối với tính năng có nguồn dữ liệu hoặc quy trình dùng chung phức tạp. PoC này không có tầng lưu trữ lâu dài hay nguồn dữ liệu mạng, vì vậy các kiểu giá trị cụ thể và cơ chế truyền phụ thuộc qua initializer là đủ.

## Q1. Biểu diễn bố cục

`WidgetLayout` lưu một cây đệ quy có thứ tự và có thể rỗng. Mỗi nút lá chứa một `Widget` bất biến, có UUID và giá trị `WidgetColor` được ghi nhận tại thời điểm tạo. Một nhóm có trục và ít nhất hai nút con chia đều không gian theo trục đó. Nhóm ngang sắp xếp các nút con từ trái sang phải. Nhóm dọc sắp xếp từ trên xuống dưới. Các tầng nhóm liền kề sử dụng trục xen kẽ.

Một mảng phẳng chứa các hình chữ nhật khiến việc thay đổi kích thước của bố cục lồng nhau trở nên khó khăn vì không lưu quan hệ giữa các ô. Cây chia nhị phân biểu diễn cấu trúc phân cấp một cách tự nhiên, nhưng việc chia đôi liên tiếp không tạo được ba phần bằng nhau. Cây đa nhánh (n-ary) có thứ tự lưu rõ các quan hệ và cho phép phần tử cùng cấp thứ ba chia đều không gian khả dụng. Chèn vào một nhóm có thể thay đổi kích thước của các phần tử cùng cấp hiện có và các nút hậu duệ của chúng. Bố cục chồng lấn tùy ý hoặc không phân vùng nằm ngoài phạm vi thiết kế.

```text
horizontal
  blue
  vertical
    pink
    horizontal
      orange
      blue
      lime
    yellow
```

Nút gốc và các nút hậu duệ đều là kiểu giá trị. Frame, trạng thái thao tác kéo và quá trình tạo định danh được quản lý bên ngoài cây. Xem [PR module bố cục](https://github.com/manhnhhdvn/ios-codingtest/pull/2).

## Q2. Tính toán frame

`frames(in:)` chia đệ quy hình chữ nhật canvas được cung cấp thành các phần bằng nhau theo trục của mỗi nhóm. Các đường biên liên tiếp được tính theo tỷ lệ chiều dài của phần tử cha, kết thúc tại biên cực đại của phần tử cha. Mỗi nút lá tạo ra một widget và frame tương ứng theo thứ tự hiển thị. Cùng một thuật toán xử lý cả hình vuông đơn vị đã chuẩn hóa và hình chữ nhật canvas thực tế.

Các frame hợp lệ phủ kín canvas, không chồng lấn phần bên trong và không có khoảng trống. Góc bo tròn chỉ là hiệu ứng hiển thị và không làm thay đổi phân vùng. Cây rỗng hoặc hình chữ nhật có phạm vi không hợp lệ hoặc không thể biểu diễn bằng số sẽ không tạo frame nào. Nếu một phần bị mất khi chia hoặc không thể biểu diễn chính xác thành các phần bằng nhau, toàn bộ kết quả tính frame sẽ bị vô hiệu. Độ chính xác số tương đối được kiểm tra trong giới hạn `1e-9`. `WidgetGeometry.isRepresentable(_:)` cho phép Domain và Presentation dùng chung phép xác thực phạm vi.

## Q3. Phép thả thuần

`dropping(_:at:)` nhận widget có UUID do bên gọi cung cấp và một điểm có tọa độ cục bộ trong canvas, được chuẩn hóa trong khoảng đóng [0, 1] trên cả hai trục. Hàm trả về một bố cục mới mà không thay đổi bố cục ban đầu.

- Lần thả hợp lệ đầu tiên lấp đầy canvas. Tọa độ không hữu hạn, tọa độ ngoài phạm vi và ID trùng lặp đều trả về bố cục ban đầu.
- Đối tượng đích là nút lá hiện có chứa điểm thả. Đường biên dùng chung thuộc về phần tử cùng cấp tiếp theo, còn biên cực đại ngoài cùng vẫn nằm trong phạm vi hợp lệ.
- Cạnh gần nhất được xác định bằng khoảng cách tương đối trong nút lá đích. Nếu các giá trị cách giá trị tối thiểu không quá `1e-12`, thứ tự ưu tiên là dưới, phía cuối (trailing), trên, phía đầu (leading).
- Nếu nút cha trực tiếp của đích có cùng trục vừa chọn, widget mới được chèn trước hoặc sau đích trong nhóm đó. Nếu không, đích trở thành một nhóm mới gồm hai nút con.
- Nếu kích thước của bất kỳ nút lá kết quả nào nhỏ hơn 1/12 chiều rộng hoặc chiều cao canvas, toàn bộ phép chèn sẽ bị từ chối (sai số cho phép `1e-9`). Quy tắc này cũng bảo vệ các widget lồng nhau hiện có khỏi bị thu nhỏ quá mức.

`CanvasMetrics` trước hết kiểm tra phạm vi bao gồm cả các biên của canvas thực tế, sau đó chỉ chuẩn hóa các điểm nằm bên trong và giới hạn kết quả do sai số làm tròn trong [0, 1]. Nhờ vậy phép thả thuần giữ nguyên hợp đồng tọa độ nghiêm ngặt. ViewModel cũng từ chối các bố cục đề xuất nếu không thể biểu diễn frame của chúng trên canvas thực tế.

## Q4. Ứng dụng và tương tác

Hình vuông sử dụng chiều rộng khả dụng trong vùng an toàn (safe area) và chiều cao còn lại phía trên bảng màu dưới cùng. Các phép đặt widget và xác định vị trí bắt đầu kéo đều dùng chung phép tính hình học. Bảng màu mặc định gồm Sky Blue, Hot Pink, Bright Yellow, Lime Green và Vibrant Orange. Bảng sử dụng các hình tròn có đường kính cố định 50 pt và khoảng cách thích ứng. Khi không thể hiển thị tất cả các mục, nút trước và sau có kích thước 44 pt cho phép truy cập từng mục theo thứ tự. Bảng màu rỗng giải phóng khoảng không gian dành cho bảng, nhờ đó canvas có thể lớn hơn. Nếu vùng hiển thị quá nhỏ để chứa các nút điều khiển, bảng màu sẽ được ẩn cho đến khi có đủ không gian.

`CanvasViewModel` sử dụng Observation của iOS 17 và quản lý lịch sử bố cục đã xác nhận cùng một phiên kéo đang hoạt động. Bộ nhận diện thao tác kéo native ghi nhận giá trị cấu hình và UUID mới khi bắt đầu kéo. ViewModel dùng phép thả thuần để suy ra mỗi bố cục xem trước từ snapshot đã xác nhận. Khi bố cục xem trước bị từ chối, trạng thái hiển thị quay về bố cục đã xác nhận và hiển thị hình tròn nổi đường kính 50 pt. Khi kết thúc kéo, phép tính được thực hiện lại từ vị trí cuối cùng và hình học hiện tại; nếu được chấp nhận thì mục có cùng UUID lập tức chuyển sang trạng thái đã xác nhận. Thả bên ngoài canvas giữ nguyên bố cục đã xác nhận. Việc đối chiếu token đảm bảo sự kiện đã hủy hoặc cũ không thể thay đổi phiên tiếp theo.

Hình đang được kéo, ô xem trước và ô đã xác nhận là cùng một mục trong một collection hiển thị. Các thay đổi hình học được animate trong khoảng 0.2 giây, bao gồm thay đổi độ bo tròn từ hình tròn nổi sang ô có bán kính góc 36 pt, di chuyển giữa các vị trí đích và thay đổi kích thước phần tử cùng cấp. Nhờ vậy, widget luôn giữ màu đặc trong suốt quá trình mở rộng và thu về, còn lời chào của canvas trống vẫn ở phía sau widget cho đến khi đặt xong. Bóng của hình đang được kéo có màu đen với opacity 50%, bán kính 10 và độ lệch dọc 2 pt. Vị trí của hình nổi bám theo ngón tay trực tiếp và Reduce Motion vô hiệu hóa animation khi đặt widget.

Lời chào hỗ trợ Dynamic Type với bố cục gọn và phương án cuộn khi không đủ chỗ. Nhãn bảng màu và ô sử dụng chuỗi bản địa hóa dành cho khả năng tiếp cận; việc kích hoạt mục màu qua công nghệ hỗ trợ cũng đặt màu đó vào giữa canvas bằng cùng phép thả. Xem [PR canvas](https://github.com/manhnhhdvn/ios-codingtest/pull/8) để biết phần triển khai thao tác kéo native, canvas thích ứng và animation.

## Mở rộng bảng màu và ngôn ngữ

`PaletteConfiguration.standard` là danh sách mặc định có thứ tự. Mỗi màu có ID ổn định và ba kênh RGB kiểu `UInt8`. Một mục có khóa tên và tên dự phòng bằng tiếng Anh. Thêm, sắp xếp lại hoặc thay thế các mục không làm thay đổi logic chọn đích thả hay hiển thị. Khi ID trùng lặp, mục đầu tiên được giữ lại.

Ví dụ, truyền một cấu hình mới tại composition root.

```swift
import WidgetDomain
import WidgetConfiguration
import WidgetPresentation

let purple = PaletteEntry(
    color: WidgetColor(id: "purple", red: 128, green: 64, blue: 255),
    nameKey: "palette.purple",
    fallbackName: "Purple"
)
let palette = PaletteConfiguration(entries: PaletteConfiguration.standard.entries + [purple])
WidgetCanvasView(configuration: palette)
```

Tiếng Anh là ngôn ngữ phát triển và dự phòng. Tài nguyên tiếng Việt và tiếng Nhật cũng được đóng gói trong bundle của package `WidgetPresentation`. UI tuân theo lựa chọn ngôn ngữ của hệ thống, còn `AppStrings` dùng `Bundle.module` để tra cứu tài nguyên. Thêm `palette.purple` vào tài nguyên bản địa hóa để dịch mục mới. Nếu thiếu chuỗi giao diện, ứng dụng sử dụng chuỗi tiếng Anh đi kèm; nếu thiếu bản dịch tên màu, ứng dụng sử dụng tên dự phòng được cấu hình. UI và các nhãn hỗ trợ khả năng tiếp cận dùng chung tài nguyên chuỗi. Nhãn widget dùng một placeholder `%@` để chèn tên màu đã bản địa hóa.

Để hỗ trợ thêm ngôn ngữ, cần có thư mục tài nguyên `.lproj`, metadata của ứng dụng chủ khai báo ngôn ngữ được hỗ trợ và cập nhật bài kiểm thử tài nguyên đi kèm cùng xác thực archive. Xem [PR bản địa hóa](https://github.com/manhnhhdvn/ios-codingtest/pull/9).

## Lịch sử và hướng mở rộng

`LayoutHistory.current` là bố cục đã xác nhận duy nhất. Lịch sử lưu tối đa 50 snapshot trước đó và hỗ trợ undo, redo và reset về bố cục rỗng có thể undo. Các lần đặt widget được chấp nhận chỉ xác nhận thay đổi một lần. Xem trước, hủy, từ chối và thao tác không làm thay đổi trạng thái đều bảo toàn lịch sử, bao gồm cả redo. Một thay đổi được xác nhận sau undo sẽ xóa lịch sử redo. Các snapshot giữ nguyên ID widget và giá trị RGB đã được ghi nhận. ViewModel cung cấp các ý định này và hủy mọi phiên kéo đang hoạt động trước khi điều hướng trong lịch sử, kể cả khi thao tác đó không khả dụng. Lịch sử đã sẵn sàng cho các nút điều khiển trong tương lai thông qua [API lịch sử](https://github.com/manhnhhdvn/ios-codingtest/pull/4); giao diện hiện tại chỉ có các điều khiển của bảng màu và canvas.

Việc xóa hoặc di chuyển một widget đã xác nhận có thể trở thành một phép thuần mới trong Domain, với quy tắc thu gọn và chuẩn hóa cấu trúc được định nghĩa rõ ràng, sau đó xác nhận snapshot kết quả thông qua lịch sử. Nếu cần lưu trữ lâu dài, có thể giải mã và xác thực biểu diễn có phiên bản của cây và các giá trị widget tại ranh giới ứng dụng. Chính sách lưu giữ và đảm bảo ghi đĩa có thể được chọn cùng với tính năng đó. Lịch sử trong PoC này được lưu trong bộ nhớ.

## CI và unsigned archive

PR tính năng và tài liệu hướng đến nhánh `develop`. Một PR tích hợp cuối cùng từ `develop` vào `main` sẽ sử dụng hai workflow GitHub Actions dưới đây. Cả hai đều yêu cầu head và base thuộc cùng repository này, sử dụng một runner tiêu chuẩn `macos-26` với giới hạn thời gian job 15 phút và không để lại thông tin xác thực checkout cho các bước tiếp theo. Cả hai checkout và xác minh chính xác commit được chỉ định bởi sự kiện.

| Workflow | Điều kiện kích hoạt và mục đích |
| --- | --- |
| [iOS CI](.github/workflows/ci.yml) | Khi mở PR tích hợp, chạy unit test native của package trên simulator iPhone khả dụng được chọn tự động và build ứng dụng Debug simulator không yêu cầu ký tại SHA của head PR. UI test native chạy riêng trong quá trình QA local. |
| [iOS unsigned archive](.github/workflows/archive.yml) | Khi đóng PR tích hợp sau khi merge thành công, build unsigned Release archive dành cho thiết bị tại SHA của merge commit, xác thực và nén archive, rồi chỉ upload file ZIP kết quả. |

Push, PR tính năng vào `develop`, các sự kiện đồng bộ và mở lại PR không khởi động các job này. PR đóng mà không merge cũng không kích hoạt job archive. Nếu có lỗi, điều tra trên máy local trước khi cho phép chạy lại. Không lưu cache runner hay artifact của CI test.

Archive sử dụng cấu hình build chung cho thiết bị iOS với code signing bị vô hiệu hóa. Quá trình xác thực kiểm tra các file dự kiến và định danh ứng dụng, kiến trúc arm64, nền tảng Mach-O iOS và phiên bản tối thiểu, việc không có dữ liệu ký hoặc dấu nhận diện fixture riêng của Debug, và giá trị tài nguyên tiếng Anh, Việt, Nhật khớp chính xác. Workflow không tạo dSYM tùy chọn để tránh giữ đường dẫn build riêng tư trong artifact dự kiến. Chỉ archive đã xác thực mới được nén, với kích thước ZIP tối đa 50 MB và thời gian lưu artifact là một ngày. Unsigned archive minh họa quy trình build và đóng gói. Việc phân phối tới thiết bị sẽ yêu cầu một quy trình ký và export được cho phép riêng. Không tạo IPA đã ký hay triển khai lên App Store.

Theo chính sách GitHub hiện hành, tài nguyên tính toán runner chuẩn do GitHub cung cấp được miễn phí cho repository công khai. Dung lượng lưu artifact có hạn mức riêng (hiện tại 500 MB đối với GitHub Free), dùng chung với GitHub Packages. Cần kiểm tra dung lượng lưu trữ còn lại và giới hạn chi phí trước khi cho phép chạy các workflow cuối cùng. Artifact của repository công khai chỉ được chứa archive ứng dụng đã xác thực và metadata tiêu chuẩn của archive. Xem [GitHub-hosted runners](https://docs.github.com/en/actions/reference/runners/github-hosted-runners), [chi phí GitHub Actions](https://docs.github.com/en/billing/concepts/product-billing/github-actions) và [hạn mức sử dụng sản phẩm](https://docs.github.com/en/billing/reference/product-usage-included).

### Tái tạo unsigned archive trên máy local

Tại thư mục gốc của repository trên macOS, sử dụng cùng cấu hình archive và xác thực như workflow. Script xác thực dùng thư viện chuẩn yêu cầu Python 3 và sử dụng các công cụ dòng lệnh của nền tảng. Kết quả được ghi vào một thư mục tạm bên ngoài checkout.

```sh
ARCHIVE_DIR="$(mktemp -d)"

xcodebuild archive \
  -project WidgetLayout.xcodeproj \
  -scheme WidgetLayout \
  -configuration Release \
  -destination 'generic/platform=iOS' \
  -archivePath "$ARCHIVE_DIR/WidgetLayout.xcarchive" \
  -derivedDataPath "$ARCHIVE_DIR/archive-derived-data" \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" DEVELOPMENT_TEAM="" \
  DEBUG_INFORMATION_FORMAT=dwarf STRIP_INSTALLED_PRODUCT=YES

python3 .github/scripts/prepare_archive.py \
  "$ARCHIVE_DIR/WidgetLayout.xcarchive" \
  "$ARCHIVE_DIR/WidgetLayout.xcarchive.zip"

printf '%s\n' "$ARCHIVE_DIR/WidgetLayout.xcarchive.zip"
```

Script xác thực sẽ báo lỗi nếu có file ngoài dự kiến trong archive, binary dành cho thiết bị không hợp lệ, ứng dụng đã được ký hoặc thông tin không khớp, tài nguyên không chính xác hoặc file kết quả vượt quá kích thước giới hạn. Lệnh local này không upload bất kỳ file nào.

## Mock truy xuất dữ liệu ký offline

Bộ [test mock Secrets Manager](tools/mock-secrets/README.md) tùy chọn sử dụng Boto3 và Moto để minh họa việc truy xuất một JSON secret giả được tạo trong lúc chạy và xử lý trường hợp không tìm thấy tài nguyên. Các test chạy trong môi trường Python cô lập, chặn yêu cầu mạng thực tế trong khi kiểm thử và không sử dụng thông tin xác thực AWS hay dữ liệu ký thật. Ứng dụng, Swift package và các workflow hosted không phụ thuộc vào công cụ này. Test đã được kiểm chứng trên macOS với Python 3.12; tài liệu cũng có hướng dẫn thiết lập bằng Windows PowerShell để chạy trên máy local.

## Kiểm chứng và phạm vi

Bộ test module native gồm 16 test của Domain (bố cục và lịch sử), 2 test của Configuration (metadata bảng màu và mục trùng lặp) và 18 test của Presentation (hình học và phân trang, trạng thái kéo, bản địa hóa đi kèm và khả năng kết hợp các module qua API công khai). Năm UI test native kiểm tra bố cục lồng nhau gồm sáu widget và thả bên ngoài, xoay ngang, thả nhanh và hủy bố cục xem trước để trở về bố cục đã xác nhận, phân trang bảng 29 màu bằng tiếng Việt, khởi chạy ứng dụng và kéo widget bằng tiếng Nhật. Tham số khởi chạy để bật bảng màu mở rộng chỉ được biên dịch vào các bản Debug.

Dưới đây là kết quả kiểm chứng độc lập trên máy local đối với bản triển khai đã merge. Số lượng test của package và UI test ứng dụng được ghi nhận từ các lượt chạy riêng biệt.

| Hạng mục | Môi trường và kết quả | PR liên quan |
| --- | --- | --- |
| Unit test module và UI test native | iPhone SE (thế hệ thứ 3), iOS 17.0: đạt 36/36 unit test và 5/5 UI test. | [#9](https://github.com/manhnhhdvn/ios-codingtest/pull/9) |
| Unit test module và UI test native | iPad (A16), iPadOS 27.2: đạt 36/36 unit test và 5/5 UI test. | [#9](https://github.com/manhnhhdvn/ios-codingtest/pull/9) |
| Build ứng dụng và animation | Các bản build Debug và Release dành cho simulator thành công; video thao tác native cho thấy hình có màu đặc mở rộng, thu nhỏ, phân bổ lại các phần tử cùng cấp và chuyển nhanh sang trạng thái đã xác nhận. | [#8](https://github.com/manhnhhdvn/ios-codingtest/pull/8), [#9](https://github.com/manhnhhdvn/ios-codingtest/pull/9) |
| Workflow CI | Test package trên máy local (36/36), build Debug simulator không ký, lint workflow và kiểm tra điều kiện kích hoạt đều đạt. | [#10](https://github.com/manhnhhdvn/ios-codingtest/pull/10) |
| Workflow archive | Tạo unsigned Release archive thực tế cho thiết bị, xác thực metadata và tài nguyên, nén và kiểm tra các trường hợp xác thực thất bại đều đạt trên máy local. Archive đã nén có dung lượng khoảng 90 KB. | [#11](https://github.com/manhnhhdvn/ios-codingtest/pull/11) |
| Mock offline | macOS Python 3.12, đạt 2/2 unit test và các kiểm tra cô lập môi trường. | [#12](https://github.com/manhnhhdvn/ios-codingtest/pull/12) |

CI chạy trên GitHub-hosted runner và việc upload artifact vẫn chưa được kiểm chứng. Cả hai workflow chưa được chạy và việc tích hợp cuối cùng vào `main` đang được tạm hoãn. Cài đặt trên thiết bị thật, export đã ký và phân phối, kiểm thử thủ công toàn diện với VoiceOver, Reduce Motion và việc gián đoạn thao tác đa điểm chạm, cũng như chạy mock trên Windows vẫn chưa được kiểm chứng.

## Phát triển với sự hỗ trợ của AI

Manh Nguyen chủ trì dự án, làm rõ yêu cầu, định hướng các quyết định về kiến trúc và thiết kế tương tác, đồng thời đặt ra tiêu chí review và kiểm chứng. Các vai trò AI Planner, Developer, Reviewer và QA phối hợp trong những phiên làm việc riêng, còn Secretary điều phối việc bàn giao. Review và QA được thực hiện riêng biệt, với các phát hiện và bằng chứng kiểm chứng gắn với đúng SHA của commit được đề xuất.

Lấy bản đã hoạt động trước đó làm cơ sở kỹ thuật, lịch sử repository được tái dựng từ điểm khởi đầu thành các PR bổ sung dần, mỗi PR có một mục đích rõ ràng. Các phiên bản được đề xuất đều đạt yêu cầu review độc lập và QA phù hợp trước khi tích hợp. Các comment trên PR ghi nhận phát hiện và bằng chứng của từng vai trò AI thông qua tài khoản GitHub cá nhân của Manh Nguyen. Tính độc lập của việc kiểm tra đến từ các phiên AI và bằng chứng riêng biệt.
