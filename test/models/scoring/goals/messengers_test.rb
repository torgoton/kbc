require_relative "goal_test_case"

class Scoring::Goals::MessengersTest < Scoring::Goals::GoalTestCase
  def score(ctx) = Scoring::Goals::Messengers.new(ctx[:game]).score_for(ctx[:chris])[:score]

  test "0 with no settlements" do
    assert_equal 0, score(build_game)
  end

  test "single settlement is a path of 1 hex" do
    assert_equal 2, score(build_game(chris_settlements: [ [ 0, 0 ] ]))
  end

  test "2 per hex of a straight chain, ends included" do
    assert_equal 8, score(build_game(chris_settlements: [ [ 7, 2 ], [ 7, 3 ], [ 7, 4 ], [ 7, 5 ] ]))
  end

  test "only the longest group counts" do
    ctx = build_game(chris_settlements: [ [ 0, 0 ], [ 0, 1 ], [ 9, 9 ], [ 9, 8 ], [ 9, 7 ] ])
    assert_equal 6, score(ctx)
  end

  test "a branching group scores its longest shortest path, not all hexes" do
    # A plus around (7,3): the longest shortest path is 3 hexes, e.g. (6,3)-(7,3)-(7,4).
    ctx = build_game(chris_settlements: [ [ 7, 2 ], [ 7, 3 ], [ 7, 4 ], [ 6, 3 ], [ 8, 3 ] ])
    assert_equal 6, score(ctx)
  end

  test "path is measured across the board, not around the group" do
    # A U-shaped group: the farthest pair, (7,2) and (9,6), is 5 apart (6 hexes),
    # though the walk along the settlements is 9 hexes.
    ctx = build_game(chris_settlements: [ [ 7, 2 ], [ 8, 2 ], [ 9, 2 ], [ 9, 3 ], [ 9, 4 ], [ 9, 5 ], [ 9, 6 ], [ 8, 6 ], [ 7, 6 ] ])
    assert_equal 12, score(ctx)
  end
end
