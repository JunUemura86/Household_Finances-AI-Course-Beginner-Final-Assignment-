# 保険の書類（PDF）（SC-10、D-4 3-6・3-7、D-5 2-2）
# - API-48 POST   /api/insurances/:insurance_id/pdfs  PDF を送って保存する（multipart の file）
# - API-49 GET    /api/insurance_pdfs/:id             PDF を開く（JSON ではなく PDF そのものを返す）
# - API-50 DELETE /api/insurance_pdfs/:id             PDF を消す（ファイルも一緒に消える）
# 保険の書類は個人情報なので、開くときもログインを確かめる（Rails の誰でも開ける住所は使わない）
class Api::InsurancePdfsController < ApplicationController
  # API-48。PDF 以外・10MB を超えるものは 422（NF-22）
  def create
    insurance = Insurance.find(params[:insurance_id])
    file = params[:file]
    return render_field_error("file", "ファイルを選んでください") unless file.respond_to?(:read)
    # 大きなファイルは、保存する前に止める
    if file.size > InsurancePdf::MAX_FILE_SIZE
      return render_field_error("file", "ファイルは#{InsurancePdf::MAX_FILE_SIZE / 1.megabyte}MBまでにしてください")
    end

    pdf = insurance.insurance_pdfs.new
    pdf.file.attach(file)
    pdf.save!
    render json: pdf_json(pdf), status: :created
  end

  # API-49。ブラウザの新しいタブで開けるよう、画面の中に表示する形（inline）で返す
  def show
    pdf = InsurancePdf.find(params[:id])
    send_data pdf.file.download, filename: pdf.file.filename.to_s, type: "application/pdf", disposition: :inline
  end

  # API-50。ファイルもすぐに消す（後回しの処理に任せない）
  def destroy
    pdf = InsurancePdf.find(params[:id])
    pdf.file.purge
    pdf.destroy!
    head :no_content
  end

  private

  def pdf_json(pdf)
    { id: pdf.id, file_name: pdf.file.filename.to_s, file_size: pdf.file.byte_size, created_at: pdf.created_at.iso8601 }
  end
end
