# frozen_string_literal: true

require "test_helper"

class ChunkIOTest < Test::Unit::TestCase
  def io(*chunks) = AdsbFov::Sources::ChunkIO.new(chunks.each)

  test "reads over the borders of the chunks" do
    io = io("abc", "", "defgh", "i")
    assert_equal(["ab", "cdefg", 7, false], [io.read(2), io.read(5), io.pos, io.eof?])
    assert_equal(["", "hi", 9, true, nil, ""], [io.read(0), io.read(10), io.pos, io.eof?, io.read(1), io.read(0)])
  end

  test "nothing to read" do
    assert_equal([true, nil], [io.eof?, io("").read(5)])
  end
end
