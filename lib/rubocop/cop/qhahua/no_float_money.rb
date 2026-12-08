module RuboCop
  module Cop
    module Qhahua
      # Marca Float en dinero: `.to_f` o `Float(...)` sobre un valor cuyo
      # nombre es de un monto. Un Float no guarda los decimales exactos y Ruby
      # y Python lo redondean distinto; para dinero se usa Money o BigDecimal.
      #
      #   # mal
      #   item.fob_usd.to_f
      #   Float(params[:price])
      #
      #   # bien
      #   Money.usd(item.fob_usd)
      #   BigDecimal(params[:price])
      class NoFloatMoney < Base
        MSG = "No uses Float para dinero: usa Money o BigDecimal.".freeze
        MONEY_NAME = /usd|fob|cif|freight|insurance|price|cost|amount|money/i
        RESTRICT_ON_SEND = %i[to_f Float].freeze

        def on_send(node)
          value = node.method?(:to_f) ? node.receiver : float_argument(node)
          add_offense(node) if value && MONEY_NAME.match?(value.source)
        end

        private
          def float_argument(node)
            node.first_argument if node.receiver.nil? && node.method?(:Float)
          end
      end
    end
  end
end
