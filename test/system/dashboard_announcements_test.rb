require "application_system_test_case"

class DashboardAnnouncementsTest < ApplicationSystemTestCase
  def sign_in(email_address:, password: "password")
    visit root_url
    panel = find("#sign-in-panel")
    set_field(panel.find("input[name='email_address']"), email_address)
    set_field(panel.find("input[name='password']"), password)
    submit_form panel.find("form")
    assert_selector "h1", text: "Dashboard"
  end

  test "dashboard shows pinned announcements and the 10 latest unpinned" do
    Announcement.create!(title: "PINNED-NEWS", body: "x", pinned: true)
    Announcement.create!(title: "OLDEST-UNPINNED", body: "x", created_at: 3.days.ago)
    10.times { |i| Announcement.create!(title: "RECENT-UNPINNED-#{i}", body: "x", created_at: (i + 1).hours.ago) }

    sign_in(email_address: "paula@example.com")
    assert_text "PINNED-NEWS"
    assert_text "RECENT-UNPINNED-0"
    assert_text "RECENT-UNPINNED-9"
    assert_no_text "OLDEST-UNPINNED"
    assert_link "All announcements"
  end
end
