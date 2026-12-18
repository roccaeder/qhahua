# "No clasificar" un grupo (#109): la decisión y la memoria se guardan sin
# subcategoría. El worker deja esas filas sin subcategoría y sin grupo, así no
# vuelven a la cola de revisión.
class AllowDismissedReviewDecisions < ActiveRecord::Migration[8.1]
  def change
    change_column_null :description_decisions, :product_family_id, true
    change_column_null :review_decisions, :product_family_id, true
  end
end
