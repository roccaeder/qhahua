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

ActiveRecord::Schema[8.1].define(version: 2026_12_18_000001) do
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
    t.index ["id", "organization_id"], name: "index_brands_on_id_and_organization_id", unique: true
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

  create_table "description_decisions", force: :cascade do |t|
    t.bigint "organization_id", null: false
    t.text "description", null: false
    t.bigint "product_family_id", null: false
    t.bigint "decided_by_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "out_of_market", default: false, null: false
    t.bigint "review_decision_id"
    t.index ["decided_by_id"], name: "index_description_decisions_on_decided_by_id"
    t.index ["organization_id", "description"], name: "index_description_decisions_on_organization_id_and_description", unique: true
    t.index ["organization_id"], name: "index_description_decisions_on_organization_id"
    t.index ["product_family_id"], name: "index_description_decisions_on_product_family_id"
    t.index ["review_decision_id"], name: "index_description_decisions_on_review_decision_id"
  end

  create_table "export_requests", force: :cascade do |t|
    t.bigint "organization_id", null: false
    t.bigint "requested_by_id", null: false
    t.string "status", default: "queued", null: false
    t.jsonb "filter", default: {}, null: false
    t.string "file_key", null: false
    t.integer "row_count"
    t.datetime "completed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["file_key"], name: "index_export_requests_on_file_key", unique: true
    t.index ["organization_id"], name: "index_export_requests_on_organization_id"
    t.index ["requested_by_id"], name: "index_export_requests_on_requested_by_id"
    t.check_constraint "status::text = ANY (ARRAY['queued'::character varying, 'processing'::character varying, 'completed'::character varying, 'failed'::character varying]::text[])", name: "export_requests_status_valid"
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
    t.string "current_step"
    t.bigint "header_warning_confirmed_by_id"
    t.datetime "header_warning_confirmed_at"
    t.index ["header_warning_confirmed_by_id"], name: "index_import_batches_on_header_warning_confirmed_by_id"
    t.index ["organization_id", "file_checksum"], name: "index_import_batches_on_organization_id_and_file_checksum", unique: true
    t.index ["uploaded_by_id"], name: "index_import_batches_on_uploaded_by_id"
    t.check_constraint "current_step IS NULL OR (current_step::text = ANY (ARRAY['check'::character varying, 'clean'::character varying, 'classify'::character varying, 'load'::character varying]::text[]))", name: "import_batches_current_step_valid"
    t.check_constraint "status::text = ANY (ARRAY['pending'::character varying, 'queued'::character varying, 'processing'::character varying, 'completed'::character varying, 'failed'::character varying]::text[])", name: "import_batches_status_valid"
  end

  create_table "materials", force: :cascade do |t|
    t.bigint "organization_id", null: false
    t.string "name", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index "organization_id, lower((name)::text)", name: "index_materials_on_organization_and_name", unique: true
    t.index ["id", "organization_id"], name: "index_materials_on_id_and_organization_id", unique: true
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

  create_table "normalized_import_items", force: :cascade do |t|
    t.bigint "organization_id", null: false
    t.bigint "import_batch_id", null: false
    t.integer "excel_row", null: false
    t.date "period_month"
    t.string "tariff_code"
    t.string "tariff_description"
    t.string "customs_office"
    t.string "declaration_number"
    t.date "declared_on"
    t.date "arrives_on"
    t.string "manifest_number"
    t.string "importer_tax_id"
    t.string "importer_name"
    t.string "supplier_name"
    t.decimal "gross_weight_kg", precision: 20, scale: 6
    t.decimal "net_weight_kg", precision: 20, scale: 6
    t.decimal "quantity_1", precision: 20, scale: 6
    t.string "unit_1"
    t.decimal "quantity_2", precision: 20, scale: 6
    t.string "unit_2"
    t.decimal "fob_usd", precision: 20, scale: 6
    t.decimal "freight_usd", precision: 20, scale: 6
    t.decimal "cfr_usd", precision: 20, scale: 6
    t.decimal "insurance_usd", precision: 20, scale: 6
    t.decimal "cif_usd", precision: 20, scale: 6
    t.string "origin_country"
    t.string "purchase_country"
    t.string "loading_port"
    t.string "transport_mode"
    t.string "carrier_agency"
    t.string "customs_agent"
    t.string "bank"
    t.string "warehouse"
    t.string "goods_condition"
    t.text "commercial_description"
    t.decimal "ad_valorem_usd", precision: 20, scale: 6
    t.decimal "igv_usd", precision: 20, scale: 6
    t.decimal "isc_usd", precision: 20, scale: 6
    t.decimal "ipm_usd", precision: 20, scale: 6
    t.decimal "specific_duties_usd", precision: 20, scale: 6
    t.decimal "surcharge_usd", precision: 20, scale: 6
    t.decimal "antidumping_usd", precision: 20, scale: 6
    t.date "shipped_on"
    t.text "description_1"
    t.text "description_2"
    t.text "description_3"
    t.text "description_4"
    t.text "description_5"
    t.string "shipping_line"
    t.string "origin_freight_agent"
    t.string "destination_freight_agent"
    t.string "customs_channel"
    t.decimal "landed_unit_usd", precision: 20, scale: 6
    t.decimal "capacity_ml", precision: 12
    t.bigint "material_id"
    t.bigint "brand_id"
    t.string "ambiguous_attributes", default: [], null: false, array: true
    t.bigint "product_family_id"
    t.decimal "classification_confidence", precision: 4, scale: 3
    t.string "classification_method"
    t.string "review_reason"
    t.bigint "candidate_family_ids", default: [], null: false, array: true
    t.boolean "is_outlier", default: false, null: false
    t.jsonb "row_errors", default: [], null: false
    t.datetime "created_at", default: -> { "CURRENT_TIMESTAMP" }, null: false
    t.datetime "updated_at", default: -> { "CURRENT_TIMESTAMP" }, null: false
    t.string "description_group"
    t.boolean "out_of_market", default: false, null: false
    t.index "organization_id, COALESCE(declared_on, '-infinity'::date) DESC, id DESC", name: "index_normalized_import_items_records_order"
    t.index ["brand_id"], name: "index_normalized_import_items_on_brand_id"
    t.index ["import_batch_id"], name: "index_normalized_import_items_on_import_batch_id"
    t.index ["material_id"], name: "index_normalized_import_items_on_material_id"
    t.index ["organization_id", "importer_name"], name: "idx_on_organization_id_importer_name_de6e18b378"
    t.index ["organization_id", "period_month"], name: "idx_on_organization_id_period_month_08c7ef6218"
    t.index ["organization_id", "product_family_id"], name: "idx_on_organization_id_product_family_id_285b70dbcc"
    t.index ["product_family_id"], name: "index_normalized_import_items_on_product_family_id"
    t.check_constraint "classification_method IS NULL OR (classification_method::text = ANY (ARRAY['rule'::character varying, 'similarity'::character varying, 'group'::character varying, 'manual'::character varying]::text[]))", name: "normalized_import_items_method_valid"
    t.check_constraint "review_reason IS NULL OR (review_reason::text = ANY (ARRAY['ambiguous'::character varying, 'unclassified'::character varying, 'suggested'::character varying]::text[]))", name: "normalized_import_items_review_reason_valid"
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
    t.boolean "retryable", default: false, null: false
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

  create_table "review_decisions", force: :cascade do |t|
    t.bigint "organization_id", null: false
    t.bigint "user_id", null: false
    t.string "description_group", null: false
    t.bigint "product_family_id", null: false
    t.integer "descriptions_count", null: false
    t.integer "rows_count", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "out_of_market", default: false, null: false
    t.datetime "reverted_at"
    t.bigint "reverted_by_id"
    t.index ["organization_id"], name: "index_review_decisions_on_organization_id"
    t.index ["product_family_id"], name: "index_review_decisions_on_product_family_id"
    t.index ["reverted_by_id"], name: "index_review_decisions_on_reverted_by_id"
    t.index ["user_id"], name: "index_review_decisions_on_user_id"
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
  add_foreign_key "description_decisions", "organizations"
  add_foreign_key "description_decisions", "product_families", column: ["product_family_id", "organization_id"], primary_key: ["id", "organization_id"]
  add_foreign_key "description_decisions", "review_decisions"
  add_foreign_key "description_decisions", "users", column: "decided_by_id"
  add_foreign_key "export_requests", "organizations"
  add_foreign_key "export_requests", "users", column: "requested_by_id"
  add_foreign_key "import_batches", "organizations"
  add_foreign_key "import_batches", "users", column: "header_warning_confirmed_by_id"
  add_foreign_key "import_batches", "users", column: "uploaded_by_id"
  add_foreign_key "materials", "organizations"
  add_foreign_key "memberships", "organizations"
  add_foreign_key "memberships", "users"
  add_foreign_key "normalized_import_items", "brands", column: ["brand_id", "organization_id"], primary_key: ["id", "organization_id"]
  add_foreign_key "normalized_import_items", "import_batches"
  add_foreign_key "normalized_import_items", "materials", column: ["material_id", "organization_id"], primary_key: ["id", "organization_id"]
  add_foreign_key "normalized_import_items", "organizations"
  add_foreign_key "normalized_import_items", "product_families", column: ["product_family_id", "organization_id"], primary_key: ["id", "organization_id"]
  add_foreign_key "pipeline_jobs", "organizations"
  add_foreign_key "product_families", "organizations"
  add_foreign_key "product_families", "subcategories", column: ["subcategory_id", "organization_id"], primary_key: ["id", "organization_id"]
  add_foreign_key "product_families", "units", column: ["unit_id", "organization_id"], primary_key: ["id", "organization_id"]
  add_foreign_key "review_decisions", "organizations"
  add_foreign_key "review_decisions", "product_families", column: ["product_family_id", "organization_id"], primary_key: ["id", "organization_id"]
  add_foreign_key "review_decisions", "users"
  add_foreign_key "review_decisions", "users", column: "reverted_by_id"
  add_foreign_key "sessions", "users"
  add_foreign_key "subcategories", "categories", column: ["category_id", "organization_id"], primary_key: ["id", "organization_id"]
  add_foreign_key "subcategories", "organizations"
  add_foreign_key "units", "organizations"
end
