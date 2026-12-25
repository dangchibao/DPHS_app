part of 'web_shell.dart';

/// Dùng cùng danh sách trang với menu. Khi thêm trang, trình biên dịch sẽ
/// nhắc bổ sung hướng dẫn. Chỉ dẫn thao tác ghi theo quyền của phiên hiện tại.
List<String> _instructions(_Tab page, WebSession session) {
  final can = session.can;
  return switch (page) {
    _Tab.home =>
      can(Permission.reports)
          ? [
              'Chọn cửa hàng và khoảng ngày cần xem.',
              'Bấm vào một cảnh báo trong Việc cần xử lý để xem các dòng liên quan.',
              'Kiểm tra tên cửa hàng ở đầu màn hình trước khi vào quầy hoặc kho.',
            ]
          : [
              'Kiểm tra tên cửa hàng ở đầu màn hình.',
              'Mở lối tắt theo công việc hoặc chọn một nhóm trong menu.',
            ],
    _Tab.sales => [
      'Tìm hoặc quét mã hàng. Chạm vào size đúng màu để thêm vào giỏ.',
      'Khi có nhiều khách trùng tên, nhập số điện thoại hoặc chuyển trang để tìm đúng người. Bấm Chọn trước khi ghi nợ.',
      'Dùng Cất giỏ để phục vụ khách khác. Mở lại trong Giỏ tạm. Nếu có cảnh báo, giữ tab và bấm Thử lưu giỏ. Sau khi đóng trình duyệt, dùng lại đúng hồ sơ và tài khoản ở cửa hàng này.',
      'Kiểm tra số lượng và Phải thu. Nếu khách trả tiền mặt, chọn mệnh giá hoặc nhập số tiền khách đưa.',
      'Bấm Thanh toán một lần. Chờ Đã bán xong rồi trả tiền thừa và in hóa đơn nếu cần.',
    ],
    _Tab.invoices => [
      'Nhập số phiếu, tên khách hoặc số điện thoại. Chọn thêm ngày nếu trùng số.',
      'Mở đúng hóa đơn và kiểm tra giờ bán, các món và số tiền đã thu.',
      'Chọn In / PDF nếu cần đưa lại hóa đơn cho khách.',
    ],
    _Tab.shift => [
      'Chọn ngày cần đối chiếu. Số liệu tính theo giờ Việt Nam.',
      if (can(Permission.reports)) 'Chọn Cả cửa hàng khi nhiều người dùng chung một két, hoặc Tôi thu để xem riêng phần của mình.',
      'Nhập Tiền đầu ca và Tiền đếm được để biết két khớp, thừa hay thiếu. Hai số này không ghi vào sổ.',
      'Nếu lệch, dò từng khoản trong bảng theo giờ, hình thức và số tiền.',
      'Chọn In phiếu đối chiếu khi cần hai người ký lúc giao ca.',
    ],
    _Tab.customers => [
      'Tìm theo số điện thoại trước khi thêm khách để tránh tạo trùng.',
      'Đối chiếu tên và số điện thoại. Bấm vào khách để xem các hóa đơn và đơn may đã mua.',
      if (can(Permission.catalog)) 'Khách mua sỉ thì chọn Sửa, bật Khách đại lý để dùng bảng giá đại lý khi bán.',
      if (can(Permission.collect))
        'Khách trả nợ thì chọn Thu nợ, kiểm tra đúng chứng từ và số tiền.',
    ],
    _Tab.holds => [
      if (can(Permission.sell))
        'Chọn khách, hàng và thời hạn giữ. Kiểm tra size trước khi xác nhận.',
      'Bấm vào phiếu để xem hàng đang giữ và in cho khách. Hàng giữ còn hạn được trừ khỏi số có thể bán.',
      if (can(Permission.sell))
        'Khi khách đến, chọn Giao hàng trên phiếu của quầy Web để thanh toán.',
      'Nếu khách không lấy, chọn Giải phóng trên phiếu của quầy Web và ghi lý do.',
    ],
    _Tab.returns => [
      'Tìm hóa đơn gốc và chọn số lượng khách trả của từng món.',
      'Nếu đổi, chọn món thay thế. Đọc kỹ số cần thu thêm hoặc hoàn lại.',
      'Nhập lý do, kiểm tra công nợ và xác nhận phiếu đổi trả.',
    ],
    _Tab.tailoring => [
      if (can(Permission.sell))
        'Chọn Nhận đơn may. Nhập khách, mẫu, số đo và các yêu cầu riêng.',
      if (can(Permission.sell)) 'Đối chiếu phụ thu từng sản phẩm, ngày hẹn và tiền cọc trước khi xác nhận.',
      if (can(Permission.sell)) 'Đơn vừa lưu mở sẵn. Chọn In phiếu may để khách giữ và để thợ xem số đo.',
      'Tìm đơn theo khách hoặc số phiếu. Xem ngày hẹn và tiến độ.',
      if (can(Permission.tailoring))
        'Mở đơn để cập nhật công đoạn sau khi thực hiện.',
      if (can(Permission.voidInvoice)) 'Khi khách bỏ đơn chưa giao, mở đơn và chọn Hủy đơn. Nhập số tiền trả lại khách, phần còn lại cửa hàng giữ. Phần chưa thu được xóa khỏi công nợ.',
    ],
    _Tab.inventory =>
      can(Permission.stock)
          ? [
              'Tìm mã hoặc tên hàng, đối chiếu đúng size và màu. Cột Còn bán đã trừ phần đang giữ ở quầy.',
              'Khi nhận hàng mới, chọn Nhập hàng và nhập số lượng từng size trên cùng một phiếu.',
              'Khi đếm lại hàng, chọn Kiểm kê, quét hoặc chọn từng size rồi nhập số đếm được. Chỉ dòng lệch được ghi vào sổ kho.',
              'Khi hàng hỏng hoặc mất, chọn Điều chỉnh kho. Chọn Tăng kho hoặc Giảm kho, nhập số dương và ghi lý do.',
              'Bấm vào một mặt hàng để xem thẻ kho: từng lần nhập, bán, trả, chuyển và số tồn sau đó.',
            ]
          : [
              'Chọn cửa hàng cần xem, tìm theo tên hoặc mã sản phẩm.',
              'Lọc các mặt hàng đã hết để kiểm tra từng size và màu.',
            ],
    _Tab.schools => [
      'Chọn trường rồi chọn lớp để xem học sinh.',
      'Kiểm tra tên học sinh và thông tin phụ huynh trước khi xem lịch sử mua.',
      if (can(Permission.catalog))
        'Khi thêm học sinh, kiểm tra lại trường và lớp trước khi lưu.',
      if (can(Permission.catalog)) 'Có sẵn danh sách trong Excel thì chọn Nhập danh sách lớp, dán các cột vào rồi kiểm tra trước khi thêm.',
    ],
    _Tab.combos => [
      'Xem các món và số lượng trong một bộ, sau đó đối chiếu giá cả bộ.',
      if (can(Permission.catalog))
        'Khi tạo combo, chọn sản phẩm và số lượng của từng món.',
      'Chọn size và màu cho từng món khi bán bộ này tại quầy.',
    ],
    _Tab.transfers => [
      'Chọn Chuyển hàng đi, kiểm tra đúng nơi nhận, từng size và số lượng. Bấm vào phiếu đã gửi để in phiếu giao kèm hàng.',
      'Khi hàng đến, mở Nhận hàng trên phiếu tương ứng. Đếm và nhập số thực nhận từng dòng, kể cả 0.',
      'Nếu nhận thiếu, ghi lý do. Kiểm tra kết quả trên phiếu sau khi xác nhận.',
      'Gửi nhầm mà nơi nhận chưa xác nhận: bấm Hủy phiếu và ghi lý do, hàng tự cộng lại vào quầy.',
      'Nơi nhận đã xác nhận rồi thì nhờ họ lập phiếu chuyển ngược lại. Phần họ ghi thiếu mà hàng đã mang về thì cộng lại bằng Điều chỉnh kho.',
    ],
    _Tab.debt => [
      'Tìm theo tên có dấu, không dấu hoặc số điện thoại. Bật lọc quá hạn khi cần.',
      'Chọn đúng khách và phiếu. Kiểm tra số dư trước khi nhập khoản thu.',
      if (can(Permission.collect)) 'Khách nợ nhiều hóa đơn thì chọn Thu gộp, phần mềm trừ hóa đơn cũ trước. Bấm biểu tượng đồng hồ để xem các lần đã thu.',
      if (can(Permission.collect)) 'Chọn cách nhận tiền, bấm Thu tiền một lần, đối chiếu số còn nợ rồi in phiếu thu cho khách.',
    ],
    _Tab.reports => [
      'Chọn phạm vi cửa hàng, thời gian và loại báo cáo.',
      'Xem ngày, cửa hàng và tổng tiền trước khi đọc từng dòng.',
      'Chọn Excel để làm việc với bảng hoặc PDF để in.',
    ],
    _Tab.catalog => [
      'Tìm tên hoặc quét mã để kiểm tra sản phẩm đã có chưa.',
      'Dùng Thêm size/màu để bổ sung cho hàng đã có. Nhiều size cùng giá thì nhập S, M, L để tạo một lần, mỗi size có mã riêng.',
      'Hàng chưa có mã vạch thì bấm Tạo mã vạch. Kiểm tra SKU, giá bán và giá vốn.',
      'Chọn Đổi giá để sửa giá mọi size của một sản phẩm cùng lúc: đặt một giá, tăng giảm theo tiền hoặc phần trăm.',
      'Ghi lý do và lưu sản phẩm. Hàng mới về cần nhập số lượng tại Kho hàng.',
    ],
    _Tab.employees => [
      'Tìm nhân viên trước khi tạo tài khoản mới.',
      'Kiểm tra cửa hàng và vai trò. Chỉ cấp quyền cần cho công việc của nhân viên.',
    ],
    _Tab.attendance => [
      'Chọn tháng và kiểm tra nhân viên cần ghi công.',
      'Chọn Chấm công, ngày làm việc trong tháng đang xem và số công rồi lưu. Khi sửa, giữ nguyên nhân viên và ngày.',
      'Nếu chưa nhận được xác nhận, chọn Thử lưu lại trong cùng hộp thoại.',
      'Nếu cần sửa, kiểm tra đúng nhân viên và ngày. Lương dùng lần chấm mới nhất.',
    ],
    _Tab.payroll => [
      'Chọn nhân viên và kỳ lương theo năm và tháng.',
      'Xem cấu hình lương, đối chiếu số công, hoa hồng và thưởng với dự tính.',
      'Chỉ chốt khi các khoản đã đúng. Phiếu vừa chốt nằm trong lịch sử, chọn In phiếu lương để giao cho nhân viên.',
      'Nếu mất phản hồi, giữ hộp thoại và thử lại cùng yêu cầu. Nếu đã đóng, xem lại kỳ lương trước khi thao tác tiếp.',
    ],
    _Tab.devices => [
      'Chọn cửa hàng và kiểm tra tên cùng mã thiết bị.',
      'Đối chiếu với máy tại cửa hàng trước khi duyệt hoặc thu hồi quyền truy cập.',
    ],
    _Tab.audit => [
      'Chọn thời gian xảy ra sự việc rồi lọc theo thao tác cần tìm.',
      'Đối chiếu người thực hiện, thời điểm và mã liên quan trong chi tiết.',
    ],
    _Tab.usage => [
      'Xem mức đã dùng trong ngày và thời điểm cập nhật.',
      'Nếu chạm giới hạn, giữ tab giao dịch đang chờ và đối chiếu chứng từ trước khi thử lại.',
    ],
    _Tab.prices => [
      'Chọn bảng giá riêng khi cần đặt giá từng mặt hàng, hoặc khuyến mãi khi muốn giảm theo đơn.',
      'Kiểm tra điều kiện về trường, khách hàng, thời gian và mức mua tối thiểu.',
      if (can(Permission.catalog)) 'Chọn đúng đơn vị tiền hoặc phần trăm trước khi lưu. Đơn cũ vẫn giữ giá đã bán.',
    ],
    _Tab.sizes => [
      'Chọn bảng size phù hợp với sản phẩm.',
      'Nhập chiều cao theo cm và cân nặng theo kg. Có thể nhập số lẻ như 145,5.',
      'Bấm Gợi ý. Nếu có hai size phù hợp, cho khách thử trước khi chọn tại quầy.',
    ],
    _Tab.fees => [
      'Nhập phí may cơ bản cho một sản phẩm.',
      'Chọn số đo, ngưỡng, độ lớn mỗi bậc và số tiền thu thêm cho mỗi bậc.',
      'Thêm từng yêu cầu riêng và mức phí. Kiểm tra tổng phụ thu trên đơn may.',
    ],
    _Tab.store => [
      'Nhập địa chỉ, số điện thoại và lời nhắn cuối phiếu. Bấm Xem phiếu mẫu để kiểm tra trước khi lưu.',
      'Phiếu in sau khi lưu dùng thông tin mới, kể cả khi in lại hóa đơn cũ.',
      'Đặt mức giảm giá tối đa của thu ngân. Quản lý và chủ cửa hàng không bị giới hạn.',
    ],
    _Tab.labels => [
      'Chọn một hoặc nhiều size. Kiểm tra màu, giá và mã vạch ở từng dòng.',
      'Bấm vào số để nhập số bản, hoặc chọn Số bản theo tồn quầy. Mỗi lần in tối đa 500 tem.',
      'Chọn khổ tem rồi xem trước. In thử một tem rồi mới in cả loạt.',
      'Có thể chọn Lưu PDF để in sau.',
    ],
    _Tab.bank => [
      'Đối chiếu tên chủ tài khoản, ngân hàng và số tài khoản.',
      'Chọn ảnh QR đúng tài khoản và kiểm tra lại trước khi lưu.',
      'QR tĩnh không báo tiền về. Kiểm tra giao dịch ngân hàng trước khi xác nhận đã thu.',
    ],
    _Tab.backup => [
      'Kiểm tra số liệu trước khi tải Excel. Tệp có chữ “chưa đủ” trong tên chỉ chứa một phần dữ liệu.',
      'Chọn nhóm dữ liệu cần tải và lưu tệp Excel ở nơi hạn chế truy cập.',
      'Muốn khôi phục toàn bộ hệ thống cần bản sao lưu cơ sở dữ liệu riêng.',
    ],
    _Tab.password => [
      'Hoàn tất giao dịch và các giỏ trước khi đổi mật khẩu.',
      'Nhập mật khẩu hiện tại, nhập mật khẩu mới rồi xác nhận lại.',
      'Sau khi đổi, đăng nhập lại bằng mật khẩu mới.',
    ],
  };
}

Future<void> _showQuickHelp(
  BuildContext context,
  _Page page,
  WebSession session,
) {
  final steps = _instructions(page.id, session);
  return showDialog<void>(
    context: context,
    useRootNavigator: false,
    builder: (context) => Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Icon(page.icon, color: AppColors.primary),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      page.title,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  CloseButton(onPressed: () => Navigator.pop(context)),
                ],
              ),
              const Divider(height: 24),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (var i = 0; i < steps.length; i++)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 16),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              CircleAvatar(
                                radius: 13,
                                backgroundColor: AppColors.primarySoft,
                                foregroundColor: AppColors.primaryDark,
                                child: Text(
                                  '${i + 1}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 14,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  steps[i],
                                  style: const TextStyle(
                                    fontSize: 16,
                                    height: 1.4,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      if (page.id == _Tab.sales || page.id == _Tab.debt)
                        const InlineMessage(
                          'Chưa có xác nhận thì giữ tab, đối chiếu chứng từ và đừng thu tiền lần nữa.',
                          tone: Tone.warning,
                        ),
                    ],
                  ),
                ),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Đã hiểu'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
