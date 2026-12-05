require "test_helper"

# 保険の書類（PDF）の API（API-48〜50）のテスト。PDF は作り物（test/fixtures/files/sample.pdf）
class Api::InsurancePdfsControllerTest < ActionDispatch::IntegrationTest
  include LoginHelper

  setup { login }

  def body = response.parsed_body

  def upload(name, filename: name, type: "application/pdf")
    Rack::Test::UploadedFile.new(file_fixture(name), type, true, original_filename: filename)
  end

  def upload_pdf(filename = "保険証券.pdf")
    post "/api/insurances/#{insurances(:medical).id}/pdfs", params: { file: upload("sample.pdf", filename:) }
  end

  test "PDF を保存すると 201 で、名前と大きさを返す。詳細の一覧にも出る" do
    upload_pdf

    assert_response :created
    assert_equal "保険証券.pdf", body["file_name"]
    assert_equal file_fixture("sample.pdf").size, body["file_size"]

    get "/api/insurances/#{insurances(:medical).id}"
    assert_equal [ "保険証券.pdf" ], response.parsed_body["pdfs"].map { |p| p["file_name"] }
  end

  test "PDF 以外は 422。名前だけ「.pdf」にしても断る" do
    post "/api/insurances/#{insurances(:medical).id}/pdfs", params: { file: upload("not_pdf.txt", type: "text/plain") }
    assert_response :unprocessable_content
    assert_equal({ "file" => "ファイルはPDFを選んでください" }, field_errors)

    post "/api/insurances/#{insurances(:medical).id}/pdfs",
         params: { file: upload("not_pdf.txt", filename: "偽物.pdf", type: "application/pdf") }
    assert_response :unprocessable_content
    assert_equal 0, InsurancePdf.count
  end

  test "10MB を超えるファイルは 422（保存する前に止める）" do
    big = Tempfile.new([ "big", ".pdf" ])
    big.binmode
    big.write("%PDF-1.4\n" + ("0" * InsurancePdf::MAX_FILE_SIZE))
    big.rewind

    post "/api/insurances/#{insurances(:medical).id}/pdfs",
         params: { file: Rack::Test::UploadedFile.new(big.path, "application/pdf", true) }

    assert_response :unprocessable_content
    assert_equal({ "file" => "ファイルは10MBまでにしてください" }, field_errors)
  end

  test "ファイルがなければ 422、ない保険は 404" do
    post "/api/insurances/#{insurances(:medical).id}/pdfs"
    assert_equal({ "file" => "ファイルを選んでください" }, field_errors)

    post "/api/insurances/0/pdfs", params: { file: upload("sample.pdf") }
    assert_response :not_found
  end

  test "開くと、PDF そのものをブラウザの中で開く形で返す" do
    upload_pdf
    get "/api/insurance_pdfs/#{body['id']}"

    assert_response :ok
    assert_equal "application/pdf", response.media_type
    assert_match(/\Ainline;/, response.headers["Content-Disposition"])
    assert_equal file_fixture("sample.pdf").binread, response.body
  end

  test "ログインしていなければ開けない" do
    upload_pdf
    id = body["id"]
    delete "/api/session"

    get "/api/insurance_pdfs/#{id}"
    assert_response :unauthorized
  end

  test "消すと、ファイルも一緒に消える" do
    upload_pdf
    pdf = InsurancePdf.find(body["id"])
    blob_id = pdf.file.blob.id

    delete "/api/insurance_pdfs/#{pdf.id}"

    assert_response :no_content
    assert_not InsurancePdf.exists?(pdf.id)
    assert_not ActiveStorage::Blob.exists?(blob_id)
  end
end
