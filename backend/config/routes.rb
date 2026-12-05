# 住所（URL）と窓口の対応（D-4 1-1、D-7 1-4）
Rails.application.routes.draw do
  # Rails が動いているかの確認用（Rails の標準）
  get "up" => "rails/health#show", as: :rails_health_check

  # API はすべて /api/ で始める（D-4 1-1）
  namespace :api do
    get "health", to: "health#show"

    # ログイン（API-14〜16）。ログインしている状態は1つだけなので、番号の付かない形（resource）にする
    resource :session, only: %i[show create destroy]

    # 収支（API-01〜04、まとめて消す API-66）
    resources :transactions, only: %i[index create update destroy] do
      post :bulk_destroy, on: :collection
    end

    # CSV 取り込み（API-05・06）。① 読み込む（保存しない）は /preview
    resources :csv_imports, only: %i[create] do
      post :preview, on: :collection
    end

    # 固定費（API-10〜13）
    resources :recurrings, only: %i[index create update destroy]

    # 予算（API-08・09）。予算は月ごとにまとめて保存するので、番号の付かない形（resource）にする
    resource :budgets, only: %i[show update]

    # 資産・月末残高（API-18〜20）
    resource :assets, only: %i[show]
    resource :balances, only: %i[show update]

    # 保険（API-43〜50）
    resources :insurances, only: %i[index show create update destroy] do
      # 保険の書類（API-48）。作るときは、どの保険の中に作るかが要る（D-4 3-6）
      resources :pdfs, only: %i[create], controller: "insurance_pdfs"
    end
    # 開く・消すは、書類の番号だけで分かる（API-49・50）
    resources :insurance_pdfs, only: %i[show destroy]

    # ローン（API-51〜65）。金利・上書き・繰上返済は、作るときだけローンの番号を入れる（D-4 3-6）
    resources :loans, only: %i[index show create update destroy] do
      get :simulation, on: :member
      resources :rates, only: %i[create], controller: "loan_rates"
      resources :overrides, only: %i[create], controller: "loan_overrides"
      resources :prepayments, only: %i[create], controller: "loan_prepayments"
    end
    resources :loan_rates, only: %i[update destroy]
    resources :loan_overrides, only: %i[update destroy]
    resources :loan_prepayments, only: %i[update destroy]

    # レポート（API-07）・ホーム（API-17）。どちらも1画面分をまとめて返す
    resource :reports, only: %i[show]
    resource :dashboard, only: %i[show]

    # 名義・口座・カード（API-21〜29）。1件を見る API（show）は画面が使わないので作らない
    resources :members, only: %i[index]
    resources :accounts, only: %i[index create update destroy]
    resources :cards, only: %i[index create update destroy]

    # 選択肢（API-30〜42）。並び順の保存は /order（例：PUT /api/categories/order）
    resources :categories, only: %i[index create update destroy] do
      put :order, on: :collection
    end
    resources :insurance_types, only: %i[index create update destroy] do
      put :order, on: :collection
    end
    resources :category_rules, only: %i[index update destroy]

    # 上のどれにも当たらない /api/ の住所は 404（D-4 1-5）
    match "*path", to: "errors#not_found", via: :all
  end

  # それ以外の住所は、すべて画面の入り口を返す（D-7 1-4）
  # ただし Rails の内部の住所（/rails/ で始まる。PDF の受け渡しなど）は除く
  root "frontend#index"
  get "*path", to: "frontend#index",
               constraints: ->(request) { !request.path.start_with?("/rails/") && request.format.html? }
end
