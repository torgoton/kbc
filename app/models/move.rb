# == Schema Information
#
# Table name: moves
#
#  id              :bigint           not null, primary key
#  action          :string
#  deliberate      :boolean
#  from            :string
#  message         :string
#  order           :integer
#  payload         :jsonb
#  reversible      :boolean
#  scores_after    :jsonb
#  snapshot_before :jsonb
#  to              :string
#  created_at      :datetime         not null
#  updated_at      :datetime         not null
#  game_id         :bigint           not null
#  game_player_id  :bigint
#
# Indexes
#
#  index_moves_on_game_id         (game_id)
#  index_moves_on_game_player_id  (game_player_id)
#
# Foreign Keys
#
#  fk_rails_...  (game_id => games.id)
#  fk_rails_...  (game_player_id => game_players.id)
#
class Move < ApplicationRecord
  SOUNDS = {
    "build"             => "build",
    "select_settlement" => "select_settlement",
    "move_settlement"   => "move",
    "pick_up_tile"      => "tile_pickup",
    "forfeit_tile"      => "tile_forfeit",
    "end_turn"          => "end_turn",
    "end_game"          => "game_end",
    "remove_settlement" => "removed",
    "activate_outpost"  => "outpost",
    "place_wall"        => "wall",
    "place_scout"       => "build",
    "place_city_hall"   => "build",
    "claim_mayor"       => "claimed"
  }.freeze

  belongs_to :game
  belongs_to :game_player, optional: true

  after_create_commit :broadcast_sound

  private

  def broadcast_sound
    GameBroadcaster.new(game).sound(sound_key)
  end

  def sound_key
    return SOUNDS[action] if SOUNDS.key?(action)
    return nil unless action == "select_action" && payload&.dig("klass")

    klass_name = payload["klass"]
    tile_class = Tiles::Tile.for_klass(klass_name)
    return "donation" if tile_class && tile_class < Tiles::Nomad::DonationTile
    return "bonus" if tile_class && tile_class < Tiles::Bonus

    klass_name.delete_suffix("Tile").downcase
  end
end
