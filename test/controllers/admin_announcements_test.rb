require "test_helper"

class AdminAnnouncementsTest < ActionDispatch::IntegrationTest
  def sign_in_as(user)
    post session_url, params: { email_address: user.email_address, password: "password" }
  end

  setup { @announcement = Announcement.create!(title: "Hello", body: "World") }

  test "a non-admin is forbidden from every action" do
    sign_in_as users(:paula)

    get admin_announcements_url
    assert_response :forbidden
    post admin_announcements_url, params: { announcement: { title: "X" } }
    assert_response :forbidden
    delete admin_announcement_url(@announcement)
    assert_response :forbidden
    assert Announcement.exists?(@announcement.id)
  end

  test "an admin sees pinned announcements first, plus the new and edit forms" do
    sign_in_as users(:chris)
    pinned = Announcement.create!(title: "Pinned", pinned: true, created_at: 1.day.ago)

    get admin_announcements_url
    assert_response :success
    assert_operator response.body.index("Pinned"), :<, response.body.index("Hello")

    get new_admin_announcement_url
    assert_response :success
    get edit_admin_announcement_url(pinned)
    assert_response :success
  end

  test "create saves a valid announcement and rejects a blank title" do
    sign_in_as users(:chris)

    assert_difference("Announcement.count", 1) do
      post admin_announcements_url, params: { announcement: { title: "News", body: "Body" } }
    end
    assert_redirected_to admin_announcements_path

    assert_no_difference("Announcement.count") do
      post admin_announcements_url, params: { announcement: { title: "" } }
    end
    assert_response :unprocessable_content
  end

  test "update saves changes and rejects a blank title" do
    sign_in_as users(:chris)

    patch admin_announcement_url(@announcement), params: { announcement: { title: "Renamed" } }
    assert_redirected_to admin_announcements_path
    assert_equal "Renamed", @announcement.reload.title

    patch admin_announcement_url(@announcement), params: { announcement: { title: "" } }
    assert_response :unprocessable_content
    assert_equal "Renamed", @announcement.reload.title
  end

  test "destroy deletes the announcement" do
    sign_in_as users(:chris)

    assert_difference("Announcement.count", -1) { delete admin_announcement_url(@announcement) }
    assert_redirected_to admin_announcements_path
  end

  test "toggle_pin flips the pinned flag" do
    sign_in_as users(:chris)

    patch toggle_pin_admin_announcement_url(@announcement)
    assert @announcement.reload.pinned?
    patch toggle_pin_admin_announcement_url(@announcement)
    assert_not @announcement.reload.pinned?
  end
end
