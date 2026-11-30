require "application_system_test_case"

class ZzDebugProbeTest < ApplicationSystemTestCase
  test "probe" do
    club = book_clubs(:one)
    club.update!(is_private: true, application_form_url: "https://test-form.com")
    club.membership_requests.create!(user: users(:two), status: :pending).approve!
    login_as users(:two)
    visit root_path
    btn = find("#book_club_#{club.id} button", text: "Joined")
    puts "RECT " + page.evaluate_script("JSON.stringify(arguments[0].getBoundingClientRect())", btn)
    puts "TOP " + page.evaluate_script("(()=>{const r=arguments[0].getBoundingClientRect();const e=document.elementFromPoint(r.x+r.width/2,r.y+r.height/2);return e && (e.outerHTML.slice(0,200))})()", btn).to_s
    page.execute_script("window.__confirms=0; const o=window.confirm; window.confirm=function(m){window.__confirms++; return false}")
    btn.click
    sleep 1
    puts "CONFIRMS " + page.evaluate_script("window.__confirms").to_s
    puts "URL " + page.current_url
  end
end
