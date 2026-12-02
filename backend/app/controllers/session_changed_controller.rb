# The apps' landing step after a sign-in or sign-out (see
# ApplicationController#native_session_changed_path). The apps normally catch
# this URL before requesting it. When it loads anyway, e.g. as the redirect of a
# native sign-in request, the page asks the app to rebuild its tabs and open `to`.
class SessionChangedController < ApplicationController
  def show
    @to = local_path(params[:to])
    # Only builds that can act on the page; others would sit on a blank one.
    redirect_to @to unless native_session_reset_supported?
  end

  private

  # Only paths on this site, so the link can't send anyone elsewhere. No
  # whitespace or control characters either: URL parsers drop tabs and
  # newlines, which turns "/<tab>/evil.example" into "//evil.example".
  LOCAL_PATH = %r{\A/(?![/\\])[^\s\x00-\x1f\x7f]*\z}

  def local_path(path)
    path.to_s.match?(LOCAL_PATH) ? path.to_s : root_path
  end
end
