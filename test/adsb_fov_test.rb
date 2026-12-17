# frozen_string_literal: true

require "test_helper"

class AdsbFovTest < Test::Unit::TestCase
  test "VERSION" do
    assert do
      ::AdsbFov.const_defined?(:VERSION)
    end
  end
end
