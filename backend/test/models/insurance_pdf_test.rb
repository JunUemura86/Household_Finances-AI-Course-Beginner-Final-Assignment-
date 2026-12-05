require "test_helper"

# T-15 保険の書類の入力チェック（D-8 ②）
class InsurancePdfTest < ActiveSupport::TestCase
  def build_pdf(io:, filename:)
    pdf = InsurancePdf.new(insurance: insurances(:medical))
    pdf.file.attach(io:, filename:)
    pdf
  end

  test "PDF なら保存できる" do
    pdf = build_pdf(io: file_fixture("sample.pdf").open, filename: "保険証券.pdf")

    assert pdf.save
    assert_equal "application/pdf", pdf.file.content_type
  end

  test "ファイルがなければ止める" do
    pdf = InsurancePdf.new(insurance: insurances(:medical))

    assert_not pdf.valid?
    assert_includes pdf.errors.full_messages, "ファイルを選んでください"
  end

  test "PDF でなければ止める" do
    pdf = build_pdf(io: file_fixture("not_pdf.txt").open, filename: "メモ.txt")

    assert_not pdf.valid?
    assert_includes pdf.errors.full_messages, "ファイルはPDFを選んでください"
  end

  test "名前だけ「.pdf」にした別のファイルは止める（中身で確かめる）" do
    pdf = build_pdf(io: file_fixture("not_pdf.txt").open, filename: "偽物.pdf")

    assert_not pdf.valid?
    assert_includes pdf.errors.full_messages, "ファイルはPDFを選んでください"
  end

  test "10MB を超えるファイルは止める（NF-22）" do
    big = StringIO.new("%PDF-1.4\n" + ("0" * InsurancePdf::MAX_FILE_SIZE))
    pdf = build_pdf(io: big, filename: "大きい.pdf")

    assert_not pdf.valid?
    assert_includes pdf.errors.full_messages, "ファイルは10MBまでにしてください"
  end

  test "保険を消すと、PDF の行も一緒に消える（D-5 4-4）" do
    build_pdf(io: file_fixture("sample.pdf").open, filename: "保険証券.pdf").save!

    assert_difference("InsurancePdf.count", -1) { insurances(:medical).destroy! }
  end
end
