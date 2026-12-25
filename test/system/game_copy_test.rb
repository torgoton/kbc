require "application_system_test_case"

class GameCopySystemTest < ApplicationSystemTestCase
  test "the confirm page fits the window with the Island on it" do
    source = Game.new(state: "waiting", options: { "decree" => "island" })
    source.add_player(users(:chris))
    source.add_player(users(:jules))
    source.save!
    source.start
    source.update_columns(state: "completed")
    sign_in(email_address: "chris@example.com")
    assert_selector "h1", text: "Dashboard"

    [ [ 1400, 1400 ], [ 390, 844 ] ].each do |width, height|
      page.driver.browser.manage.window.resize_to(width, height)
      visit copy_game_path(source)
      assert_selector ".copy-preview #island"
      assert_equal 0, page.evaluate_script("document.documentElement.scrollWidth - document.documentElement.clientWidth"), "at #{width}px"
    end
  end
end
