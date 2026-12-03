# 家族共通のパスワード（NF-15・NF-16）
# パスワードそのものはどこにも保存せず、元に戻せない形（ハッシュ）だけを .env の APP_PASSWORD_HASH に置く
module AppPassword
  # パスワードのハッシュが .env に書かれていないときのエラー
  class NotConfigured < StandardError; end

  module_function

  def correct?(password)
    BCrypt::Password.new(hash_from_env).is_password?(password)
  end

  # パスワードからハッシュを作る（bin/rails app:password_hash で使う）
  def create_hash(password)
    BCrypt::Password.create(password).to_s
  end

  def hash_from_env
    value = ENV["APP_PASSWORD_HASH"].to_s
    raise NotConfigured if value.blank?
    raise NotConfigured unless BCrypt::Password.valid_hash?(value)

    value
  end
end
