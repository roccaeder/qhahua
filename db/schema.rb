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

ActiveRecord::Schema[8.1].define(version: 2026_12_09_000002) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "fuzzystrmatch"
  enable_extension "pg_catalog.plpgsql"
  enable_extension "pg_trgm"
  enable_extension "unaccent"

  create_table "active_storage_attachments", force: :cascade do |t|
    t.string "name", null: false
    t.string "record_type", null: false
    t.bigint "record_id", null: false
    t.bigint "blob_id", null: false
    t.datetime "created_at", null: false
    t.index ["blob_id"], name: "index_active_storage_attachments_on_blob_id"
    t.index ["record_type", "record_id", "name", "blob_id"], name: "index_active_storage_attachments_uniqueness", unique: true
  end

  create_table "active_storage_blobs", force: :cascade do |t|
    t.string "key", null: false
    t.string "filename", null: false
    t.string "content_type"
    t.text "metadata"
    t.string "service_name", null: false
    t.bigint "byte_size", null: false
    t.string "checksum"
    t.datetime "created_at", null: false
    t.index ["key"], name: "index_active_storage_blobs_on_key", unique: true
  end

  create_table "active_storage_variant_records", force: :cascade do |t|
    t.bigint "blob_id", null: false
    t.string "variation_digest", null: false
    t.index ["blob_id", "variation_digest"], name: "index_active_storage_variant_records_uniqueness", unique: true
  end

  create_table "brands", force: :cascade do |t|
    t.bigint "organization_id", null: false
    t.string "name", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index "organization_id, lower((name)::text)", name: "index_brands_on_organization_and_name", unique: true
    t.index ["organization_id"], name: "index_brands_on_organization_id"
  end

  create_table "categories", force: :cascade do |t|
    t.bigint "organization_id", null: false
    t.string "name", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index "organization_id, lower((name)::text)", name: "index_categories_on_organization_and_name", unique: true
    t.index ["id", "organization_id"], name: "index_categories_on_id_and_organization_id", unique: true
    t.index ["organization_id"], name: "index_categories_on_organization_id"
  end

  create_table "classification_rules", force: :cascade do |t|
    t.bigint "organization_id", null: false
    t.bigint "product_family_id", null: false
    t.string "name", null: false
    t.string "match_key", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["organization_id", "match_key"], name: "index_classification_rules_on_organization_id_and_match_key", unique: true
    t.index ["organization_id"], name: "index_classification_rules_on_organization_id"
    t.index ["product_family_id"], name: "index_classification_rules_on_product_family_id"
  end

  create_table "import_batches", force: :cascade do |t|
    t.bigint "organization_id", null: false
    t.bigint "uploaded_by_id", null: false
    t.string "status", default: "pending", null: false
    t.string "file_checksum", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.date "period_from"
    t.date "period_to"
    t.integer "declared_rows"
    t.integer "rows_read"
    t.integer "rows_with_errors"
    t.index ["organization_id", "file_checksum"], name: "index_import_batches_on_organization_id_and_file_checksum", unique: true
    t.index ["uploaded_by_id"], name: "index_import_batches_on_uploaded_by_id"
    t.check_constraint "status::text = ANY (ARRAY['pending'::character varying, 'queued'::character varying, 'processing'::character varying, 'completed'::character varying, 'failed'::character varying]::text[])", name: "import_batches_status_valid"
  end

  create_table "materials", force: :cascade do |t|
    t.bigint "organization_id", null: false
    t.string "name", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index "organization_id, lower((name)::text)", name: "index_materials_on_organization_and_name", unique: true
    t.index ["organization_id"], name: "index_materials_on_organization_id"
  end

  create_table "memberships", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.bigint "organization_id", null: false
    t.string "role", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["organization_id"], name: "index_memberships_on_organization_id"
    t.index ["user_id", "organization_id"], name: "index_memberships_on_user_id_and_organization_id", unique: true
    t.index ["user_id"], name: "index_memberships_on_user_id"
  end

  create_table "organizations", force: :cascade do |t|
    t.string "name", null: false
    t.string "slug", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["slug"], name: "index_organizations_on_slug", unique: true
  end

  create_table "pipeline_jobs", force: :cascade do |t|
    t.bigint "organization_id", null: false
    t.string "kind", null: false
    t.string "status", default: "pending", null: false
    t.jsonb "payload", null: false
    t.integer "attempts", default: 0, null: false
    t.datetime "run_after", default: -> { "CURRENT_TIMESTAMP" }, null: false
    t.text "last_error"
    t.datetime "started_at"
    t.datetime "finished_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["organization_id"], name: "index_pipeline_jobs_on_organization_id"
    t.index ["run_after", "id"], name: "index_pipeline_jobs_pending", where: "((status)::text = 'pending'::text)"
    t.check_constraint "status::text = ANY (ARRAY['pending'::character varying, 'running'::character varying, 'completed'::character varying, 'failed'::character varying]::text[])", name: "pipeline_jobs_status_valid"
  end

  create_table "product_families", force: :cascade do |t|
    t.bigint "organization_id", null: false
    t.bigint "subcategory_id", null: false
    t.string "name", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "unit_id", null: false
    t.index "subcategory_id, lower((name)::text)", name: "index_product_families_on_subcategory_and_name", unique: true
    t.index ["id", "organization_id"], name: "index_product_families_on_id_and_organization_id", unique: true
    t.index ["organization_id"], name: "index_product_families_on_organization_id"
    t.index ["subcategory_id"], name: "index_product_families_on_subcategory_id"
    t.index ["unit_id"], name: "index_product_families_on_unit_id"
  end

  create_table "sessions", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "ip_address"
    t.string "user_agent"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id"], name: "index_sessions_on_user_id"
  end

  create_table "subcategories", force: :cascade do |t|
    t.bigint "organization_id", null: false
    t.bigint "category_id", null: false
    t.string "name", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index "category_id, lower((name)::text)", name: "index_subcategories_on_category_and_name", unique: true
    t.index ["category_id"], name: "index_subcategories_on_category_id"
    t.index ["id", "organization_id"], name: "index_subcategories_on_id_and_organization_id", unique: true
    t.index ["organization_id"], name: "index_subcategories_on_organization_id"
  end

  create_table "units", force: :cascade do |t|
    t.bigint "organization_id", null: false
    t.string "name", null: false
    t.string "symbol", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index "organization_id, lower((name)::text)", name: "index_units_on_organization_and_name", unique: true
    t.index "organization_id, lower((symbol)::text)", name: "index_units_on_organization_and_symbol", unique: true
    t.index ["id", "organization_id"], name: "index_units_on_id_and_organization_id", unique: true
    t.index ["organization_id"], name: "index_units_on_organization_id"
  end

  create_table "users", force: :cascade do |t|
    t.string "email_address", null: false
    t.string "password_digest", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["email_address"], name: "index_users_on_email_address", unique: true
  end

  add_foreign_key "active_storage_attachments", "active_storage_blobs", column: "blob_id"
  add_foreign_key "active_storage_variant_records", "active_storage_blobs", column: "blob_id"
  add_foreign_key "brands", "organizations"
  add_foreign_key "categories", "organizations"
  add_foreign_key "classification_rules", "organizations"
  add_foreign_key "classification_rules", "product_families", column: ["product_family_id", "organization_id"], primary_key: ["id", "organization_id"]
  add_foreign_key "import_batches", "organizations"
  add_foreign_key "import_batches", "users", column: "uploaded_by_id"
  add_foreign_key "materials", "organizations"
  add_foreign_key "memberships", "organizations"
  add_foreign_key "memberships", "users"
  add_foreign_key "pipeline_jobs", "organizations"
  add_foreign_key "product_families", "organizations"
  add_foreign_key "product_families", "subcategories", column: ["subcategory_id", "organization_id"], primary_key: ["id", "organization_id"]
  add_foreign_key "product_families", "units", column: ["unit_id", "organization_id"], primary_key: ["id", "organization_id"]
  add_foreign_key "sessions", "users"
  add_foreign_key "subcategories", "categories", column: ["category_id", "organization_id"], primary_key: ["id", "organization_id"]
  add_foreign_key "subcategories", "organizations"
  add_foreign_key "units", "organizations"
end
