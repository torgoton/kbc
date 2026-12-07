require "test_helper"

class AdminUsersTest < ActionDispatch::IntegrationTest
  def sign_in_as(user)
    post session_url, params: { email_address: user.email_address, password: "password" }
  end

  test "the Users table lists newest first, with each handle linking to that player" do
    sign_in_as users(:chris)
    users(:paula).update!(created_at: 1.day.from_now)

    get admin_url

    newest_first = User.order(created_at: :desc, id: :desc).map { |u| [ u.handle, admin_user_path(u) ] }
    assert_equal newest_first, css_select("#admin-users tbody a").map { |a| [ a.text, a["href"] ] }
  end

  test "an admin sees a player's account, statistics and completed games" do
    sign_in_as users(:chris)

    get admin_user_url(users(:paula))

    assert_select "#profile-account", /Paula.*paula@example\.com/m
    assert_select "#profile-stats th", "Peak"
    assert_select "#profile-completed-games h2", "Completed Games"
    assert_select "form[action=?]", password_profile_path, count: 0
  end

  test "a player who is not an admin cannot see a player's page, even their own" do
    sign_in_as users(:paula)

    get admin_user_url(users(:paula))

    assert_response :forbidden
  end
end
