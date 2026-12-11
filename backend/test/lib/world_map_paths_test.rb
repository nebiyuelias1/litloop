require "test_helper"

class WorldMapPathsTest < ActiveSupport::TestCase
  test "paths only use absolute moves, relative lines and closes" do
    assert_equal %w[M Z l], WorldMapPaths::PATHS.values.join.scan(/[A-Za-z]/).uniq.sort
  end

  test "every valid country code has a shape or a projected point" do
    missing = CountryCodes::CODES.reject { |code| WorldMapPaths.marker_position(code) }
    assert_empty missing
  end

  test "bounding boxes sit inside the map, centres inside their box" do
    WorldMapPaths::BBOXES.each do |code, (x, y, w, h)|
      assert_operator x, :>=, 0, code
      assert_operator x + w, :<=, WorldMapPaths::WIDTH, code
      assert_operator y + h, :<=, WorldMapPaths::HEIGHT, code
    end

    cx, cy = WorldMapPaths.center("ET")
    x, y, w, h = WorldMapPaths.bbox("ET")
    assert_includes (x..x + w), cx
    assert_includes (y..y + h), cy
  end

  test "frames the mainland of countries with far-flung parts" do
    # Alaska and Hawaii would otherwise widen the US box to most of the map.
    assert_operator WorldMapPaths.bbox("US")[2], :<, 150
  end

  test "tiny and shapeless countries get a dot marker" do
    assert WorldMapPaths.needs_marker?("RW")
    assert WorldMapPaths.needs_marker?("SG")
    assert_not WorldMapPaths.needs_marker?("ET")
  end

  test "projected points land where the map draws the country" do
    # Rwanda has a shape, so its projected capital should fall inside it.
    x, y = WorldMapPaths.project(-1.94, 29.87)
    bx, by, bw, bh = WorldMapPaths.bbox("RW")
    assert_includes (bx - 1..bx + bw + 1), x
    assert_includes (by - 1..by + bh + 1), y
  end

  test "Pacific points west of the map edge wrap to the right" do
    x, = WorldMapPaths::POINTS.fetch("WS")
    assert_operator x, :>, WorldMapPaths::WIDTH * 0.9
  end
end
