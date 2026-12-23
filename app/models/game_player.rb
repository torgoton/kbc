# == Schema Information
#
# Table name: game_players
#
#  id                :bigint           not null, primary key
#  bonus_scores      :jsonb            not null
#  clock_started_at  :datetime
#  hand              :json
#  notes             :text
#  order             :integer
#  rating_after      :integer
#  rating_before     :integer
#  resigned_at       :datetime
#  supply            :json
#  taken_from        :json
#  tiles             :json
#  time_remaining_ms :integer
#  created_at        :datetime         not null
#  updated_at        :datetime         not null
#  game_id           :integer          not null
#  user_id           :integer          not null
#
# Indexes
#
#  index_game_players_on_game_id  (game_id)
#  index_game_players_on_user_id  (user_id)
#
# Foreign Keys
#
#  fk_rails_...  (game_id => games.id)
#  fk_rails_...  (user_id => users.id)
#
class GamePlayer < ApplicationRecord
  belongs_to :game
  belongs_to :player, foreign_key: :user_id, class_name: "User"

  has_many :moves, dependent: :destroy
  has_many :chat_messages, dependent: :destroy

  validates :notes, length: { maximum: 2_000 }

  scope :in_player_order, -> { order(order: :asc) }

  # Game-log line for the start of this player's turn: "Round 1: Chris reveals a Canyon card".
  def reveal_message(round)
    names = Array(hand).map { |c| Boards::Board.card_name(c) }
    list = names.size > 2 ? "#{names[0..-2].join(', ')}, and #{names.last}" : names.join(" and ")
    "Round #{round}: #{player.handle} reveals #{names.one? ? "a #{list} card" : "#{list} cards"}"
  end

  # Terrains the hand offers. A card is one terrain letter, or two for a Marshlands
  # dual card ("GB" = Grass or Swamp). Tolerates legacy hands stored as a bare string.
  # Native Soil's terrain is always on offer too, as if it were in every hand.
  def hand_terrains
    (Array(hand).compact.flat_map(&:chars) + Array(game&.native_soil)).uniq
  end

  # Temple: settlements taken off the board wait here (outside the supply) until next turn,
  # when they return to the supply as "due" extra mandatory builds.
  # Both are ordered lists of piece types ("settlement" or "wagon"); older saves stored a count.
  def set_aside_count = temple_pieces("set_aside").size
  def temple_due = temple_pieces("temple_due").size

  # Only set-aside settlements hold the game ending off; meeples never do.
  def set_aside_settlements_count = temple_pieces("set_aside").count("settlement")

  def set_aside_settlement!(piece = "settlement")
    supply["set_aside"] = temple_pieces("set_aside") + [ piece ]
  end

  # Set-aside pieces never rejoin the supply: they stay owed until the mandatory action builds them.
  def start_temple_turn!
    supply["temple_due"] = temple_pieces("set_aside")
    supply["set_aside"] = []
    supply.delete("temple_built")
    supply.delete("temple_pick")
  end

  def end_temple_turn!
    supply["temple_due"] = []
    supply.delete("mandatory_start")
    supply.delete("temple_built")
    supply.delete("temple_pick")
  end

  # Temple pieces still owed this turn: those due, less those already built.
  def owed_temple_pieces
    owed = temple_pieces("temple_due").dup
    Array(supply["temple_built"]).each { |piece| (i = owed.index(piece)) && owed.delete_at(i) }
    owed
  end

  # Once only owed pieces are left (they come after the regular builds), they may be built in
  # any order: the piece types to choose between.
  def temple_piece_choices(remaining)
    owed = owed_temple_pieces
    remaining.positive? && remaining <= owed.size ? owed.uniq : []
  end

  # The piece the next mandatory build places, if it is an owed one: the chosen type, else the
  # earliest set aside.
  def next_temple_piece(remaining)
    choices = temple_piece_choices(remaining)
    choices.include?(supply["temple_pick"]) ? supply["temple_pick"] : choices.first
  end

  def temple_piece_built!(piece)
    supply["temple_built"] = Array(supply["temple_built"]) + [ piece ]
    supply.delete("temple_pick")
  end

  def temple_pieces(key)
    value = supply[key]
    value.is_a?(Array) ? value : Array.new(value.to_i, "settlement")
  end

  # Cathedral: a stock of settlements to build with the tile. It starts at 1 when the tile is
  # collected and stays, idle, if the tile is lost.
  def cathedral_count = supply["cathedral"].to_i

  def add_cathedral!
    supply["cathedral"] = cathedral_count + 1
  end

  def spend_cathedral!
    supply["cathedral"] = cathedral_count - 1
  end

  # A Bonus tile counts from the turn after it is acquired (acquired tiles start "used").
  def bonus_tile_active?(klass)
    (tiles || []).any? { |t| t["klass"] == klass && !t["used"] }
  end

  def settlements_remaining
    supply["settlements"].to_i
  end

  def settlements_remaining?
    settlements_remaining > 0
  end

  def decrement_supply!
    supply["settlements"] -= 1
  end

  def increment_supply!
    supply["settlements"] += 1
  end

  def warriors_remaining
    supply["warriors"].to_i
  end

  def warriors_remaining?
    warriors_remaining > 0
  end

  def add_warriors!(n)
    supply["warriors"] = warriors_remaining + n
  end

  def decrement_warrior_supply!
    supply["warriors"] = warriors_remaining - 1
  end

  def increment_warrior_supply!
    supply["warriors"] = warriors_remaining + 1
  end

  def ships_remaining
    supply["ships"].to_i
  end

  def ships_remaining?
    ships_remaining > 0
  end

  def add_ships!(n)
    supply["ships"] = ships_remaining + n
  end

  def decrement_ship_supply!
    supply["ships"] = ships_remaining - 1
  end

  def increment_ship_supply!
    supply["ships"] = ships_remaining + 1
  end

  def wagons_remaining
    supply["wagons"].to_i
  end

  def wagons_remaining?
    wagons_remaining > 0
  end

  def add_wagons!(n)
    supply["wagons"] = wagons_remaining + n
  end

  def decrement_wagon_supply!
    supply["wagons"] = wagons_remaining - 1
  end

  def increment_wagon_supply!
    supply["wagons"] = wagons_remaining + 1
  end

  def return_piece_to_supply!(meeple)
    case meeple
    when "warrior" then increment_warrior_supply!
    when "ship"    then increment_ship_supply!
    when "wagon"   then increment_wagon_supply!
    else                increment_supply!
    end
  end

  def remove_piece_from_supply!(meeple)
    case meeple
    when "warrior" then decrement_warrior_supply!
    when "ship"    then decrement_ship_supply!
    when "wagon"   then decrement_wagon_supply!
    else                decrement_supply!
    end
  end

  def city_halls_remaining
    supply["city_halls"].to_i
  end

  def city_halls_remaining?
    city_halls_remaining > 0
  end

  def add_city_halls!(n)
    supply["city_halls"] = city_halls_remaining + n
  end

  def decrement_city_hall_supply!
    supply["city_halls"] = city_halls_remaining - 1
  end

  def increment_city_hall_supply!
    supply["city_halls"] = city_halls_remaining + 1
  end

  def supply_hash
    {
      "warrior"   => warriors_remaining,
      "ship"      => ships_remaining,
      "wagon"     => wagons_remaining,
      "city_hall" => city_halls_remaining
    }
  end

  def held_tile_locations
    (tiles || []).map { |t| t["from"] }.to_set
  end

  def holds_tile?(klass: nil, from: nil)
    (tiles || []).any? do |t|
      (klass.nil? || t["klass"] == klass) && (from.nil? || t["from"] == from)
    end
  end

  def usable_tiles
    (tiles || []).reject { |t| t["used"] }
  end

  # Bazaar: while it copies another tile's action, that tile's name stands for the Bazaar tile,
  # so the copied action checks and uses up the Bazaar and leaves the original alone. The
  # marker is cleared when the Bazaar is used up (mark_tile_used!) or the action ends
  # (TurnEngine#reset_to_mandatory).
  # Spy Network does the same, standing in for the Bazaar ("copy_via" names the tile it uses up).
  def bazaar_copy = supply["bazaar_copy"]
  def copy_tile = supply["copy_via"] || "BazaarTile"

  def clear_copy!
    supply.delete("bazaar_copy")
    supply.delete("copy_via")
  end
  def extra_cards = supply["extra_cards"].to_i
  def add_extra_card! = supply["extra_cards"] = extra_cards + 1
  def clear_extra_cards! = supply.delete("extra_cards")

  def start_copy!(target_klass, via: nil)
    supply["bazaar_copy"] = target_klass
    supply["copy_via"] = via if via
  end

  # The mandatory builds this turn started with, once the first build or lock has moved the count.
  def mandatory_start = supply["mandatory_start"]
  def mandatory_start!(count) = supply["mandatory_start"] = count

  def pick_temple_piece!(piece) = supply["temple_pick"] = piece

  # A build that paused for a Plateaus choice: the hex built, and the engine's reaction state.
  def plateau = supply["plateau"]
  def plateau_from = plateau&.dig("from")
  def pause_for_plateau!(from:, reaction_done:, emptied:) = supply["plateau"] = { "from" => from, "reaction_done" => reaction_done, "emptied" => emptied }
  def clear_plateau! = supply.delete("plateau")

  def mark_tile_used!(klass)
    if copying_through_bazaar?(klass)
      klass = copy_tile
      clear_copy!
    end
    idx = (tiles || []).find_index { |t| t["klass"] == klass && !t["used"] }
    return unless idx
    updated = tiles.dup
    updated[idx] = updated[idx].merge("used" => true)
    self.tiles = updated
  end

  def mark_tile_permanently_used!(klass)
    idx = (tiles || []).find_index { |t| t["klass"] == klass && !t["used"] }
    return unless idx
    updated = tiles.dup
    updated[idx] = updated[idx].merge("used" => true, "permanent" => true)
    self.tiles = updated
  end

  def mark_tile_unpermanent!(klass)
    idx = (tiles || []).find_index { |t| t["klass"] == klass && t["permanent"] }
    return unless idx
    updated = tiles.dup
    updated[idx] = updated[idx].except("permanent").merge("used" => false)
    self.tiles = updated
  end

  def reset_tiles!
    self.tiles = (tiles || []).map { |t| t["permanent"] ? t : t.merge("used" => false).except("fresh") }
  end

  # A tile acquired this turn is used and "fresh": it can't be copied by the Bazaar either.
  def receive_tile!(klass, from:)
    self.tiles = (tiles || []) + [ { "klass" => klass, "from" => from, "used" => true, "fresh" => true } ]
  end

  def remove_tile_from!(from)
    self.tiles = (tiles || []).reject { |t| t["from"] == from }
  end

  def restore_tile!(klass, from:, used:)
    self.tiles = (tiles || []) + [ { "klass" => klass, "from" => from, "used" => used } ]
  end

  def find_unused_tile(klass)
    klass = copy_tile if copying_through_bazaar?(klass)
    (tiles || []).find { |t| t["klass"] == klass && !t["used"] }
  end

  def copying_through_bazaar?(klass)
    klass == bazaar_copy && (tiles || []).any? { |t| t["klass"] == copy_tile && !t["used"] }
  end

  def mark_tile_unused!(klass)
    idx = (tiles || []).find_index { |t| t["klass"] == klass && t["used"] }
    return unless idx
    updated = tiles.dup
    updated[idx] = updated[idx].merge("used" => false)
    self.tiles = updated
  end

  def resigned?
    resigned_at.present?
  end

  # Root-cause reuse: the resign flow (mark resigned, log the move, complete
  # the game) is shared by the resign action, claim victory, and the timed
  # game sweep job. deliberate: true for a player's own resignation or an
  # opponent's claim; false when it's a consequence of the sweep job noticing
  # an abandoned clock, not a direct action by anyone.
  def resign!(message:, deliberate:, by: self)
    return if resigned?
    update!(resigned_at: Time.current)
    game.move_count += 1
    game.moves.create!(
      order: game.move_count,
      game_player: (by if deliberate), # the timeout sweep's resignation is nobody's act
      action: "resign",
      message: message,
      deliberate: deliberate,
      reversible: false
    )
    game.complete!
  end
end
