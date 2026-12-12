require "test_helper"

class Tiles::ActionMessageTest < ActiveSupport::TestCase
  NAMES = Boards::Board::TERRAIN_NAMES

  def msg_for(klass, hand: nil) = klass.new(0).action_message(player_handle: "Chris", terrain_names: NAMES, hand:)

  test "terrain-dependent tiles name the single terrain" do
    assert_equal "Chris must build on a Grass hex", msg_for(Tiles::Location::OracleTile, hand: [ "G" ])
    assert_equal "Chris must move a settlement to a Grass hex", msg_for(Tiles::Location::BarnTile, hand: [ "G" ])
    assert_equal "Chris must place a stone wall on a Grass hex", msg_for(Tiles::Location::QuarryTile, hand: [ "G" ])
  end

  test "terrain-dependent tiles list every held terrain until one is locked" do
    assert_equal "Chris must build on a Grass or Desert hex", msg_for(Tiles::Location::OracleTile, hand: %w[G D])
    assert_equal "Chris must build on a Grass, Desert, or Water hex", msg_for(Tiles::Location::CathedralTile, hand: %w[G D W])
    assert_equal "Chris must move a settlement to a Grass, Desert, Flowers, or Water hex", msg_for(Tiles::Location::BarnTile, hand: %w[G D F W])
    assert_equal "Chris must place a stone wall on a Grass or Desert hex", msg_for(Tiles::Location::QuarryTile, hand: %w[G D])
  end

  test "a dual Grass / Swamp card lists both terrains" do
    assert_equal "Chris must build on a Grass or Swamp hex", msg_for(Tiles::Location::OracleTile, hand: %w[G B])
    assert_equal "Chris must move a settlement to a Grass, Swamp, or Desert hex", msg_for(Tiles::Location::BarnTile, hand: %w[G B D])
  end

  test "fixed-terrain tiles ignore the hand" do
    assert_equal "Chris must build on a Desert hex", msg_for(Tiles::Location::OasisTile, hand: %w[G W])
    assert_equal "Chris must move a settlement to a Water hex", msg_for(Tiles::Location::HarborTile, hand: %w[G D])
  end

  test "tiles that ignore the card say what they do instead" do
    {
      Tiles::Location::WatchtowerTile => "Chris must build next to an opponent's settlement",
      Tiles::Location::VillageTile => "Chris must build next to at least 3 of their settlements",
      Tiles::Location::WaterMillTile => "Chris must build next to water",
      Tiles::Location::UniversityTile => "Chris must build next to a silver or gold hex",
      Tiles::Location::MountainStationTile => "Chris must build next to a mountain",
      Tiles::Location::FountainTile => "Chris must build next to exactly 1 of their settlements and no opponent's",
      Tiles::Bonus::CanoeBonusTile => "Chris must build on a Water or Swamp hex",
      Tiles::Location::BarracksTile => "Chris must place or remove a warrior",
      Tiles::Location::LighthouseTile => "Chris must place, move, or remove their ship",
      Tiles::Location::WagonTile => "Chris must place, move, or remove their wagon"
    }.each do |klass, expected|
      assert_equal expected, msg_for(klass, hand: %w[G D]), klass.name
    end
  end
end
