module Catalog
  # "Si la descripción contiene estas palabras, es de esta familia." Cuando
  # coinciden varias, gana la de más palabras; ese criterio lo aplica Python.
  #
  # Las palabras no se repiten en la empresa aunque cambien las mayúsculas o las
  # tildes: "Termo" y "TÉRMO" son lo mismo. Python compara con match_key.
  class ClassificationRule < ApplicationRecord
    include NamedRecord

    # Una sola de estas palabras aparece en productos de todo tipo: como regla
    # clasificaría mal cientos de filas. Con otra palabra al lado sí sirve.
    GENERIC_WORDS = %w[
      articulo articulos accesorio accesorios bolsa bolsas caja cajas contenedor contenedores
      envase envases juego juegos parte partes pieza piezas producto productos recipiente recipientes set
    ].to_set.freeze
    # Igual que words() en Python: la puntuación separa las palabras.
    WORD = /[a-z0-9]+/

    belongs_to :product_family

    before_validation { self.match_key = I18n.transliterate(name.to_s).downcase.squish }
    validate :match_key_not_taken
    validate :not_a_generic_word

    def keywords = match_key.to_s.scan(WORD)

    private
      def match_key_not_taken
        return if match_key.blank? || !self.class.where(match_key: match_key).where.not(id: id).exists?

        errors.add(:name, :taken)
      end

      def not_a_generic_word
        words = keywords
        errors.add(:name, :generic, word: words.first) if words.one? && GENERIC_WORDS.include?(words.first)
      end
  end
end
