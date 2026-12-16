# El worker agrupa las descripciones que ninguna regla reconoce (#90): cada
# fila guarda el nombre de su grupo, y el método "group" y el motivo
# "suggested" pasan a ser válidos.
class AddDescriptionGroupToNormalizedImportItems < ActiveRecord::Migration[8.1]
  METHOD_CHECK = "normalized_import_items_method_valid"
  REASON_CHECK = "normalized_import_items_review_reason_valid"

  def up
    add_column :normalized_import_items, :description_group, :string
    replace_checks(methods: %w[rule similarity group], reasons: %w[ambiguous unclassified suggested])
  end

  def down
    replace_checks(methods: %w[rule similarity], reasons: %w[ambiguous unclassified])
    remove_column :normalized_import_items, :description_group
  end

  private
    def replace_checks(methods:, reasons:)
      remove_check_constraint :normalized_import_items, name: METHOD_CHECK
      remove_check_constraint :normalized_import_items, name: REASON_CHECK
      add_check_constraint :normalized_import_items,
        "classification_method IS NULL OR classification_method IN (#{quoted(methods)})", name: METHOD_CHECK
      add_check_constraint :normalized_import_items,
        "review_reason IS NULL OR review_reason IN (#{quoted(reasons)})", name: REASON_CHECK
    end

    def quoted(values)
      values.map { |value| connection.quote(value) }.join(", ")
    end
end
