require "csv"
require "open-uri"

BOOKS_CSV_URL = "https://raw.githubusercontent.com/nebiyuelias1/book-scraper/refs/heads/main/data/ethiopian_books.csv".freeze

namespace :import_books do
  desc "Import books from csv into db"
  task sync_books: :environment do
    begin
      csv_text = URI.open(BOOKS_CSV_URL).read
      csv = CSV.parse(csv_text, headers: true, encoding: "UTF-8")

      total_books_imported = 0
      csv.each do |row|
        next if row["author"].blank?
        puts "#{row["title"]}"

        title = row["title"]
        total_books_imported += 1

        Book.find_or_create_by!(title: title) do |t|
          t.author = row["author"]
          t.description = row["description"]

          if row["published_at"].present?
            t.published_at = begin
              row["published_at"].to_date
            rescue Date::Error
              # Fallback for year-only strings
              Date.new(row["published_at"].to_i, 1, 1) if row["published_at"].match?(/^\d{4}$/)
            end
          end

          # Only from its own column: published_at is the edition's date.
          t.first_published_year = row["first_published_year"].presence

          t.language = row["language"]
          t.cover_image = row["cover_image"]
          t.publisher = row["publisher"]
          t.isbn = row["isbn"]
          t.source = row["source"]
          t.source_url = row["url"]
          t.title_en = row["title_en"]
          t.title_romanized = row["title_romanized"]
          t.author_romanized = row["author_romanized"]
          t.page_count = row["page_count"]
          t.source_categories = [ row["category"] ]
        end

        print "."
      end
      puts "Imported a total of: #{total_books_imported} books."
    end
  end

  desc "Give books already imported from the csv their category, and with it their genres (DRY_RUN=1 to preview)"
  task add_categories: :environment do
    rows = CSV.parse(URI.open(BOOKS_CSV_URL).read, headers: true, encoding: "UTF-8")
    dry_run = ENV["DRY_RUN"].present?
    result = Books::ImportCategories.new(rows, dry_run: dry_run).call

    puts "#{dry_run ? "Would tag" : "Tagged"} #{result.tagged} books. #{result.no_genre} have a category that isn't a genre, " \
         "#{result.already_tagged} already had a genre, #{result.not_found} aren't in the catalogue."
  end
end
