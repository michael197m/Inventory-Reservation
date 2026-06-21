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

ActiveRecord::Schema[8.1].define(version: 2026_06_20_170000) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"

  create_table "inventory_items", force: :cascade do |t|
    t.integer "available_quantity", default: 0, null: false
    t.integer "committed_quantity", default: 0, null: false
    t.datetime "created_at", null: false
    t.bigint "location_id", null: false
    t.integer "reserved_quantity", default: 0, null: false
    t.datetime "updated_at", null: false
    t.bigint "variant_id", null: false
    t.index ["location_id"], name: "index_inventory_items_on_location_id"
    t.index ["variant_id", "location_id"], name: "index_inventory_items_on_variant_id_and_location_id", unique: true
    t.index ["variant_id"], name: "index_inventory_items_on_variant_id"
    t.check_constraint "available_quantity >= (reserved_quantity + committed_quantity)", name: "inventory_items_allocations_within_available"
    t.check_constraint "available_quantity >= 0", name: "inventory_items_available_quantity_nonnegative"
    t.check_constraint "committed_quantity >= 0", name: "inventory_items_committed_quantity_nonnegative"
    t.check_constraint "reserved_quantity >= 0", name: "inventory_items_reserved_quantity_nonnegative"
  end

  create_table "locations", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "name"
    t.datetime "updated_at", null: false
  end

  create_table "products", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "name"
    t.bigint "shop_id", null: false
    t.datetime "updated_at", null: false
    t.index ["shop_id"], name: "index_products_on_shop_id"
  end

  create_table "reservation_audit_logs", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "event", null: false
    t.string "message"
    t.jsonb "metadata", default: {}, null: false
    t.string "new_status", null: false
    t.string "previous_status"
    t.bigint "reservation_id", null: false
    t.datetime "updated_at", null: false
    t.index ["event"], name: "index_reservation_audit_logs_on_event"
    t.index ["reservation_id"], name: "index_reservation_audit_logs_on_reservation_id"
  end

  create_table "reservations", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.datetime "expires_at"
    t.string "idempotency_key", null: false
    t.bigint "location_id", null: false
    t.integer "quantity", null: false
    t.bigint "shop_id", null: false
    t.string "status", null: false
    t.datetime "updated_at", null: false
    t.bigint "variant_id", null: false
    t.index ["expires_at"], name: "index_reservations_on_expires_at"
    t.index ["location_id"], name: "index_reservations_on_location_id"
    t.index ["shop_id", "idempotency_key"], name: "index_reservations_on_shop_id_and_idempotency_key", unique: true
    t.index ["shop_id"], name: "index_reservations_on_shop_id"
    t.index ["status"], name: "index_reservations_on_status"
    t.index ["variant_id"], name: "index_reservations_on_variant_id"
    t.check_constraint "quantity > 0", name: "reservations_quantity_positive"
    t.check_constraint "status::text <> 'reserved'::text OR expires_at IS NOT NULL", name: "reservations_reserved_expires_at_present"
    t.check_constraint "status::text = ANY (ARRAY['reserved'::character varying, 'committed'::character varying, 'cancelled'::character varying, 'expired'::character varying]::text[])", name: "reservations_status_valid"
  end

  create_table "shops", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "name"
    t.datetime "updated_at", null: false
  end

  create_table "variants", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "name"
    t.bigint "product_id", null: false
    t.string "sku"
    t.datetime "updated_at", null: false
    t.index ["product_id", "sku"], name: "index_variants_on_product_id_and_sku", unique: true
    t.index ["product_id"], name: "index_variants_on_product_id"
  end

  add_foreign_key "inventory_items", "locations"
  add_foreign_key "inventory_items", "variants"
  add_foreign_key "products", "shops"
  add_foreign_key "reservation_audit_logs", "reservations"
  add_foreign_key "reservations", "locations"
  add_foreign_key "reservations", "shops"
  add_foreign_key "reservations", "variants"
  add_foreign_key "variants", "products"
end
