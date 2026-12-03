# ログイン（SC-16、D-4 3-1）
# - API-14 GET    /api/session  ログインしているかと、合言葉（CSRF トークン）を返す
# - API-15 POST   /api/session  パスワードを確かめてログインする
# - API-16 DELETE /api/session  ログアウトする
class Api::SessionsController < ApplicationController
  # ログインしていなくても使える（D-4 3-1）
  skip_before_action :require_login

  # API-14
  def show
    render json: session_json
  end

  # API-15
  def create
    password = params[:password].to_s
    return render_password_error("パスワードを入力してください") if password.empty?

    lock = LoginLock.current
    lock.with_lock do
      # ロック中は、パスワードが正しくても入れない（NF-17）
      return render_locked(lock) if lock.locked?

      if AppPassword.correct?(password)
        lock.record_success!
        login!
        return render json: session_json
      end

      lock.record_failure!
      return render_locked(lock) if lock.locked?

      render_password_error("パスワードが違います（あと#{lock.remaining_attempts}回まちがえると、5分間ログインできなくなります）")
    end
  rescue AppPassword::NotConfigured
    render json: { errors: [ { message: "パスワードが設定されていません。README の手順で .env に APP_PASSWORD_HASH を書いてください" } ] },
           status: :service_unavailable
  end

  # API-16
  def destroy
    reset_session
    head :no_content
  end

  private

  # ログインする前の入館証を捨ててから、新しい入館証を渡す
  # （ログイン前に盗まれた入館証を、そのまま使われないようにするため）
  def login!
    reset_session
    session[:logged_in] = true
  end

  def session_json
    { logged_in: logged_in?, csrf_token: form_authenticity_token }
  end

  # パスワードの間違いは「入力の間違い」として 422 で返す（D-4 1-5）
  def render_password_error(message)
    render json: { errors: [ { field: "password", message: } ] }, status: :unprocessable_content
  end

  # ロック中は 429 で返す（D-4 1-5、NF-17）
  def render_locked(lock)
    until_time = lock.locked_until.in_time_zone.strftime("%H:%M")
    render json: { errors: [ { message: "パスワードを5回続けて間違えたため、5分間ログインできません。#{until_time} 以降にもう一度お試しください" } ],
                   locked_until: lock.locked_until.in_time_zone.iso8601 },
           status: :too_many_requests
  end
end
