# The one place game code goes to tell a player something happened.
module Notifier
  EVENTS = {
    "your_turn" => "Your turn",
    "invited" => "Invited to a game",
    "declined" => "Invitation declined",
    "game_ended" => "Game ended",
    "chat" => "Chat message"
  }.freeze
end
