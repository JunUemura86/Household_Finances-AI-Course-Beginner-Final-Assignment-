# すべての窓口の土台
# - ログインしていなければ 401 を返す（D-4 3-1）
# - 作る・直す・消す（POST・PATCH・PUT・DELETE）ときは、なりすまし防止の合言葉（CSRF トークン）を確かめる（D-4 1-4）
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

  # 合言葉が合わないのは、ほとんどがログインの期限切れか、別のタブでのログアウト。
  # ログインしていないときと同じく 401 にして、ログイン画面に移ってもらう
  rescue_from ActionController::InvalidAuthenticityToken do
    render_unauthorized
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
end
