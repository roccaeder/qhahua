require "test_helper"
require "rubocop"
require Rails.root.join("lib/rubocop/cop/qhahua/no_float_money")

class NoFloatMoneyTest < ActiveSupport::TestCase
  test "flags to_f on a money value" do
    assert_equal 1, offenses("item.fob_usd.to_f").size
    assert_equal 1, offenses("total_price.to_f").size
  end

  test "flags Float() on a money value" do
    assert_equal 1, offenses("Float(params[:amount])").size
  end

  test "allows BigDecimal and Money for money" do
    assert_empty offenses("BigDecimal(item.fob_usd)")
    assert_empty offenses("Money.usd(item.fob_usd)")
  end

  test "allows to_f on values that are not money" do
    assert_empty offenses("(loaded / total).to_f")
    assert_empty offenses("Float(params[:ratio])")
  end

  private
    def offenses(code)
      source = RuboCop::ProcessedSource.new(code.dup, RuboCop::TargetRuby::DEFAULT_VERSION, "app/models/example.rb")
      cop = RuboCop::Cop::Qhahua::NoFloatMoney.new(RuboCop::Config.new("Qhahua/NoFloatMoney" => { "Enabled" => true }))
      RuboCop::Cop::Commissioner.new([ cop ]).investigate(source).offenses
    end
end
