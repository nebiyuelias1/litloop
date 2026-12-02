# The apps' landing step after a sign-in or sign-out (see
# ApplicationController#native_session_changed_path). The apps normally catch
# this URL before requesting it. When it loads anyway, e.g. as the redirect of a
# native sign-in request, the page asks the app to rebuild its tabs and open `to`.
class SessionChangedController < ApplicationController
  def show
    @to = local_path(params[:to])
    redirect_to @to unless hotwire_native_app?
  end

  private

  # Only paths on this site, so the link can't send anyone elsewhere.
  def local_path(path)
    path = path.to_s
    path.start_with?("/") && !path.start_with?("//", "/\\") ? path : root_path
  end
end
