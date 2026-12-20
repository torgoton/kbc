require "test_helper"

# What a Turn remembers about a player (Plateaus pause, Temple picks, Bazaar copy, extra cards, the
# mandatory count it started with) lives in player.supply beside the piece counts. GamePlayer is
# the only place that knows those keys, so they can move out of supply later by editing one file.
class TurnKeysTest < ActiveSupport::TestCase
  KEYS = %w[plateau mandatory_start temple_pick temple_built temple_due bazaar_copy copy_via extra_cards].freeze

  test "only GamePlayer touches the turn keys in supply" do
    pattern = /supply(\[|\.delete\(|\.dig\(|\.fetch\()\s*"(#{KEYS.join("|")})"/
    offenders = Dir[Rails.root.join("app/**/*.{rb,erb}")].reject { |f| f.end_with?("app/models/game_player.rb") }
                                                         .select { |f| File.read(f).match?(pattern) }
    assert_empty offenders.map { |f| f.delete_prefix("#{Rails.root}/") }
  end

  test "plateau, copy, extra card and mandatory start round-trip through accessors" do
    gp = GameScenario.new.game_player(0)
    gp.pause_for_plateau!(from: [ 3, 4 ], reaction_done: true, emptied: 2)
    assert_equal [ 3, 4 ], gp.plateau_from
    assert_equal({ "from" => [ 3, 4 ], "reaction_done" => true, "emptied" => 2 }, gp.clear_plateau!)
    assert_nil gp.plateau_from

    gp.start_copy!("OasisTile", via: "SpyNetworkTile")
    assert_equal "OasisTile", gp.bazaar_copy
    assert_equal "SpyNetworkTile", gp.copy_tile
    gp.clear_copy!
    gp.start_copy!("OasisTile")
    assert_equal "BazaarTile", gp.copy_tile

    gp.add_extra_card!
    gp.add_extra_card!
    assert_equal 2, gp.extra_cards
    gp.clear_extra_cards!
    assert_equal 0, gp.extra_cards

    gp.mandatory_start!(3)
    assert_equal 3, gp.mandatory_start
    gp.end_temple_turn!
    assert_nil gp.mandatory_start
  end
end
