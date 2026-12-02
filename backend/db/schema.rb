# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_12_03_000011) do
  create_table "accounts", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.bigint "member_id", null: false
    t.string "bank_name", null: false
    t.string "label", null: false
    t.boolean "is_active", default: true, null: false
    t.integer "sort_order", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["member_id"], name: "index_accounts_on_member_id"
  end

  create_table "balances", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.date "balance_month", null: false
    t.integer "amount", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "balance_month"], name: "index_balances_on_account_id_and_balance_month", unique: true
    t.index ["account_id"], name: "index_balances_on_account_id"
  end

  create_table "budgets", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.bigint "category_id", null: false
    t.date "target_month"
    t.integer "amount", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["category_id", "target_month"], name: "index_budgets_on_category_id_and_target_month", unique: true
  end

  create_table "cards", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.bigint "member_id", null: false
    t.string "company", limit: 20, null: false
    t.string "label", null: false
    t.bigint "debit_account_id", null: false
    t.boolean "is_active", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["debit_account_id"], name: "index_cards_on_debit_account_id"
    t.index ["member_id"], name: "index_cards_on_member_id"
  end

  create_table "categories", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.string "name", null: false
    t.string "kind", limit: 20, null: false
    t.boolean "is_active", default: true, null: false
    t.integer "sort_order", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end

  create_table "category_rules", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.string "keyword", null: false
    t.bigint "category_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["category_id"], name: "index_category_rules_on_category_id"
    t.index ["keyword"], name: "index_category_rules_on_keyword", unique: true
  end

  create_table "csv_imports", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.bigint "card_id", null: false
    t.string "file_name", null: false
    t.datetime "imported_at", null: false
    t.integer "row_count", null: false
    t.integer "skipped_count", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["card_id"], name: "index_csv_imports_on_card_id"
  end

  create_table "members", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.string "name", null: false
    t.integer "sort_order", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end

  create_table "recurrings", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.string "name", null: false
    t.integer "amount"
    t.bigint "category_id", null: false
    t.bigint "account_id", null: false
    t.integer "cycle_months", null: false
    t.integer "pay_day", null: false
    t.date "start_month", null: false
    t.date "end_month"
    t.date "recorded_through", null: false
    t.boolean "is_active", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_recurrings_on_account_id"
    t.index ["category_id"], name: "index_recurrings_on_category_id"
  end

  create_table "transaction_items", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.bigint "transaction_id", null: false
    t.bigint "category_id", null: false
    t.integer "amount"
    t.integer "sort_order", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["category_id"], name: "index_transaction_items_on_category_id"
    t.index ["transaction_id", "category_id"], name: "index_transaction_items_on_transaction_id_and_category_id", unique: true
  end

  create_table "transactions", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.date "date", null: false
    t.string "kind", limit: 20, null: false
    t.integer "amount", null: false
    t.string "payee"
    t.bigint "account_id"
    t.bigint "card_id"
    t.text "memo"
    t.string "source", limit: 20, null: false
    t.bigint "csv_import_id"
    t.bigint "recurring_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_transactions_on_account_id"
    t.index ["card_id"], name: "index_transactions_on_card_id"
    t.index ["csv_import_id"], name: "index_transactions_on_csv_import_id"
    t.index ["date"], name: "index_transactions_on_date"
    t.index ["recurring_id", "date"], name: "index_transactions_on_recurring_id_and_date", unique: true
  end

  add_foreign_key "accounts", "members"
  add_foreign_key "balances", "accounts"
  add_foreign_key "budgets", "categories"
  add_foreign_key "cards", "accounts", column: "debit_account_id"
  add_foreign_key "cards", "members"
  add_foreign_key "category_rules", "categories"
  add_foreign_key "csv_imports", "cards"
  add_foreign_key "recurrings", "accounts"
  add_foreign_key "recurrings", "categories"
  add_foreign_key "transaction_items", "categories"
  add_foreign_key "transaction_items", "transactions"
  add_foreign_key "transactions", "accounts"
  add_foreign_key "transactions", "cards"
  add_foreign_key "transactions", "csv_imports"
  add_foreign_key "transactions", "recurrings", on_delete: :nullify
end
