module Catalog
  # "Si la descripción contiene estas palabras, es de esta familia." Cuando
  # coinciden varias, gana la de más palabras; ese criterio lo aplica Python.
  #
  # Las palabras no se repiten en la empresa aunque cambien las mayúsculas o las
  # tildes: "Termo" y "TÉRMO" son lo mismo. Python compara con match_key.
  class ClassificationRule < ApplicationRecord
    include NamedRecord

    belongs_to :product_family

    before_validation { self.match_key = I18n.transliterate(name.to_s).downcase.squish }
    validate :match_key_not_taken

    private
      def match_key_not_taken
        return if match_key.blank? || !self.class.where(match_key: match_key).where.not(id: id).exists?

        errors.add(:name, :taken)
      end
  end
end
