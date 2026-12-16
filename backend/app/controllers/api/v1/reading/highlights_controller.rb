module Api
  module V1
    module Reading
      # PUT /api/v1/reading/books/:book_id/highlights: the device's full,
      # current set of highlights for one book; replaces what's stored.
      # Body: { highlights: [{ created, text, note, chapter, page, color }],
      #         book: { title, authors, ... } (optional) }
      class HighlightsController < BaseController
        self.max_body_size = 2.megabytes

        def update
          book_key = params[:book_id]
          unless ReadingBook.valid_key?(book_key)
            return render_api_error(:unprocessable_content, "invalid_book_id", "Unrecognised book id.")
          end

          highlights = params[:highlights]
          unless highlights.is_a?(Array)
            return render_api_error(:unprocessable_content, "invalid_highlights", "`highlights` must be an array.")
          end
          if highlights.size > ReadingSync::ReplaceHighlights::MAX_HIGHLIGHTS
            return render_api_error(:unprocessable_content, "too_many_highlights",
              "Send at most #{ReadingSync::ReplaceHighlights::MAX_HIGHLIGHTS} highlights per book.")
          end

          book = params[:book] if params[:book].is_a?(ActionController::Parameters)
          result = ReadingSync::ReplaceHighlights.new(user: current_api_user, book_key: book_key,
            highlights: highlights, book: book).call
          render json: result.to_h
        end
      end
    end
  end
end
