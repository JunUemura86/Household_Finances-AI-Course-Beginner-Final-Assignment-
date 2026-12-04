# すべての窓口の土台
# - ログインしていなければ 401 を返す（D-4 3-1）
# - 作る・直す・消す（POST・PATCH・PUT・DELETE）ときは、なりすまし防止の合言葉（CSRF トークン）を確かめる（D-4 1-4）
# - 見つからないときは 404、入力の間違いは 422 を、日本語のメッセージで返す（D-4 1-5）
class ApplicationController < ActionController::API
  include ActionController::Cookies
  include ActionController::RequestForgeryProtection

  protect_from_forgery with: :exception
  # API モードでは、Rails の設定（config.action_controller の値）が、後から足した合言葉の機能に届かない。
  # そのため自分で読む。テストの環境だけは合言葉の確認を切る設定になっている（config/environments/test.rb）
  self.allow_forgery_protection = Rails.configuration.action_controller.allow_forgery_protection != false
  # 依頼が、このアプリの画面から来たかも確かめる（Rails の標準ではオンの設定）
  self.forgery_protection_origin_check = true
  before_action :require_login

  # 送られた JSON を、Rails が自動で「もの」の名前で包み直さないようにする。
  # 窓口では、受け取ってよい項目を params.permit で1つずつ選ぶ
  wrap_parameters false

  # 合言葉が合わないのは、ほとんどがログインの期限切れか、別のタブでのログアウト。
  # ログインしていないときと同じく 401 にして、ログイン画面に移ってもらう
  rescue_from ActionController::InvalidAuthenticityToken do
    render_unauthorized
  end

  rescue_from ActiveRecord::RecordNotFound do
    render json: { errors: [ { message: "見つかりません" } ] }, status: :not_found
  end

  rescue_from ActiveRecord::RecordInvalid do |error|
    render_record_errors(error.record)
  end

  # 並び替えで送られてきた番号が、今の一覧とそろっていない（別のタブで追加・削除した直後など）
  rescue_from Sortable::OrderMismatch do
    render json: { errors: [ { message: "並び順を保存できませんでした。画面を読み込み直してから、もう一度お試しください" } ] },
           status: :unprocessable_content
  end

  private

  def logged_in?
    session[:logged_in] == true
  end

  def require_login
    render_unauthorized unless logged_in?
  end

  def render_unauthorized
    render json: { errors: [ { message: "ログインしてください" } ] }, status: :unauthorized
  end

  # 入力の間違い（422）を、項目ごとの日本語のメッセージで返す（D-4 1-5）
  # 例：{ "errors": [ { "field": "bank_name", "message": "銀行名を入力してください" } ] }
  # field は JSON の項目名にそろえる（名義なら member ではなく member_id）。項目に結び付かないものは field を付けない
  def render_record_errors(record)
    errors = record.errors.map do |error|
      item = { message: error.full_message }
      item[:field] = json_field_name(record, error.attribute) unless error.attribute == :base
      item
    end
    render json: { errors: }, status: :unprocessable_content
  end

  # 年月の指定（例：?month=2026-11）を、その月の1日の日付にする。正しくなければ 422 を返して nil
  MONTH_FORMAT = /\A\d{4}-(0[1-9]|1[0-2])\z/
  def month_param
    month = params[:month].to_s
    return Date.strptime(month, "%Y-%m") if month.match?(MONTH_FORMAT)

    render_field_error("month", "月を正しく指定してください")
    nil
  end

  # 名義の指定（例：?member_id=1）。付いていなければ nil（夫婦合計）。
  # 数でなければ 422 を返して false（呼んだ側は false なら何もせずに終わる）
  def member_param
    value = params[:member_id].presence
    return nil if value.nil?

    Integer(value.to_s, 10, exception: false).tap do |id|
      render_field_error("member_id", "名義を正しく指定してください") if id.nil?
    end || false
  end

  # field が nil なら、項目に結び付かない間違い（field を付けない）
  def render_field_error(field, message)
    render json: { errors: [ { field:, message: }.compact ] }, status: :unprocessable_content
  end

  def json_field_name(record, attribute)
    association = record.class.reflect_on_association(attribute)
    association&.belongs_to? ? association.foreign_key.to_s : attribute.to_s
  end
end
