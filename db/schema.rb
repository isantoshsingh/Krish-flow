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

ActiveRecord::Schema[8.0].define(version: 2025_07_03_131211) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"

  create_table "lands", force: :cascade do |t|
    t.string "location"
    t.decimal "size_value"
    t.string "size_unit"
    t.decimal "size_in_biswas"
    t.bigint "landowner_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["landowner_id"], name: "idx_lands_landowner"
  end

  create_table "lease_snapshots", force: :cascade do |t|
    t.bigint "land_id", null: false
    t.bigint "farmer_id"
    t.string "financial_year"
    t.decimal "investment_amount"
    t.decimal "expected_profit"
    t.date "start_date"
    t.date "end_date"
    t.string "status"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.text "notes"
    t.index ["farmer_id", "status"], name: "idx_lease_snapshots_farmer_status"
    t.index ["land_id"], name: "index_lease_snapshots_on_land_id"
    t.index ["status", "financial_year"], name: "idx_lease_snapshots_status_fy"
    t.index ["status", "start_date"], name: "idx_lease_snapshots_status_start_date"
  end

  create_table "notifications", force: :cascade do |t|
    t.bigint "lease_snapshot_id", null: false
    t.string "notification_type", null: false
    t.string "title", null: false
    t.text "message"
    t.string "status", default: "pending", null: false
    t.string "priority", default: "medium", null: false
    t.date "due_date"
    t.datetime "sent_at"
    t.decimal "amount_due"
    t.string "payment_type"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["due_date"], name: "index_notifications_on_due_date"
    t.index ["lease_snapshot_id", "notification_type"], name: "index_notifications_on_lease_snapshot_id_and_notification_type"
    t.index ["lease_snapshot_id"], name: "index_notifications_on_lease_snapshot_id"
    t.index ["notification_type"], name: "index_notifications_on_notification_type"
    t.index ["status", "priority", "due_date"], name: "idx_notifications_status_priority_date"
    t.index ["status"], name: "index_notifications_on_status"
  end

  create_table "payments", force: :cascade do |t|
    t.bigint "lease_snapshot_id", null: false
    t.decimal "amount"
    t.date "payment_date"
    t.string "mode"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "payment_type", default: "return_payment", null: false
    t.text "notes"
    t.index ["lease_snapshot_id", "payment_type", "amount"], name: "idx_payments_lease_type_amount"
    t.index ["lease_snapshot_id"], name: "index_payments_on_lease_snapshot_id"
    t.index ["payment_date", "payment_type"], name: "idx_payments_date_type"
    t.index ["payment_type"], name: "index_payments_on_payment_type"
  end

  create_table "people", force: :cascade do |t|
    t.string "name"
    t.string "phone"
    t.string "village"
    t.string "district"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end

  add_foreign_key "lands", "people", column: "landowner_id"
  add_foreign_key "lease_snapshots", "lands"
  add_foreign_key "lease_snapshots", "people", column: "farmer_id"
  add_foreign_key "notifications", "lease_snapshots"
  add_foreign_key "payments", "lease_snapshots"
end
