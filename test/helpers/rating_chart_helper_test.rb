require "test_helper"

class RatingChartHelperTest < ActionView::TestCase
  test "one point per game, labeled axes" do
    html = rating_chart([ 1520, 1500, 1500 ])
    assert_equal 3, html.scan("<circle").size
    assert_includes html, "Game number"
    assert_includes html, "Rating"
  end

  test "single game and flat history render" do
    assert_equal 1, rating_chart([ 1500 ]).scan("<circle").size
    assert_not_includes rating_chart([ 1500, 1500 ]), "NaN"
  end

  test "a long history keeps the game number ticks readable" do
    labels = rating_chart([ 1500 ] * 250).scan(/class="x-tick"/).size
    assert_operator labels, :<=, 11
  end

  test "no games shows a message instead of a chart" do
    assert_includes rating_chart([]), "No rated games yet"
    assert_not_includes rating_chart([]), "<svg"
  end
end
