namespace :review_account do
  desc "Seed the App Review account with realistic data (usage: bin/rails review_account:seed EMAIL=review@example.com [REVIEW_ACCOUNT_PASSWORD=...])"
  task seed: :environment do
    result = ReviewAccount.new(email: ENV["EMAIL"]).call

    puts "Review account #{result.created? ? 'created' : 'already existed'}: #{result.user.email_address}"
    if result.created?
      puts "Password (store it in App Store Connect review notes and Play Console app access; it is not shown again):"
      puts result.password
    end
    puts "Activities: #{result.user.activities.count}, planned routes: #{result.user.planned_routes.count}"
  rescue ReviewAccount::Refused => e
    abort "review_account:seed refused: #{e.message}"
  end
end
