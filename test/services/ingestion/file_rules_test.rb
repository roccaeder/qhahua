require "test_helper"

class Ingestion::FileRulesTest < ActiveSupport::TestCase
  MAX = Ingestion::FileRules::MAX_BYTES

  test "accepts an xlsx up to the maximum size" do
    assert Ingestion::FileRules.check(filename: "octubre.xlsx", byte_size: MAX).success?
    assert Ingestion::FileRules.check(filename: "OCTUBRE.XLSX", byte_size: 1).success?
  end

  test "rejects other extensions" do
    %w[octubre.xls octubre.csv octubre.xlsx.exe octubre].each do |filename|
      assert_equal :invalid_file_type, Ingestion::FileRules.check(filename: filename, byte_size: 1).error, filename
    end
  end

  test "rejects empty files and files over the maximum" do
    [ 0, MAX + 1 ].each do |byte_size|
      assert_equal :file_too_large, Ingestion::FileRules.check(filename: "octubre.xlsx", byte_size: byte_size).error
    end
  end

  test "the maximum is 200 MB" do
    assert_equal 200.megabytes, MAX
  end
end
