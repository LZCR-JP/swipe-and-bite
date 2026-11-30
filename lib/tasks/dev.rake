namespace :dev do
  desc "Create a confirmed 20-person plan to preview the long Attending list (development only)"
  task big_nomikai: :environment do
    abort "dev:big_nomikai can only run in development." unless Rails.env.development?

    host_email = ENV["DEMO_HOST_EMAIL"].to_s.strip.downcase
    abort "Set DEMO_HOST_EMAIL to an existing development account." if host_email.blank?

    host = User.find_by(email: host_email)
    abort "No development account found for #{host_email}. Create the account first." unless host

    # Only one ongoing plan per host is allowed (DB index), and this plan starts as ongoing before it is confirmed.
    if host.nomikais.ongoing.exists?
      abort "This account has an active plan. Finish or cancel it first."
    end

    venue = Venue.where.not(name: [nil, ""]).first
    abort "No venue in the database. Run `bin/rails demo:seed` (or a real search) first." unless venue

    guest_names = %w[Haruto Yui Sota Hina Ren Aoi Yuto Sakura Riku Mei
                     Kaito Yuna Sora Rin Hayato Mio Daiki Saki Kenta]
    plan_name = "Big Demo Plan (20 people)"

    gathering = nil
    ActiveRecord::Base.transaction do
      host.nomikais.where(name: plan_name).destroy_all

      gathering = host.nomikais.create!(
        name: plan_name,
        area: "Shibuya",
        group_size: 20,
        budget_per_person: 5_000,
        meal_period: "dinner",
        matches_found_at: Time.current
      )
      guest_names.each do |name|
        gathering.participants.create!(nickname: name, completed_at: Time.current)
      end

      # Same steps as NomikaisController#select_candidate with decision: "confirm".
      candidate = gathering.candidates.create!(venue: venue, rank: 1, reason: "Dev preview; no live search used.")
      gathering.candidates.where.not(id: candidate.id).update_all(selected: false)
      candidate.update!(selected: true)
      gathering.decision_round += 1
      gathering.confirm_restaurant!

      # Same update ParticipantsController#rsvp makes when a guest answers "attending".
      gathering.voting_participants.find_each do |participant|
        participant.update!(attendance: "attending", attendance_responded_at: Time.current)
      end
    end

    url_options = Rails.application.config.action_mailer.default_url_options || { host: "localhost", port: 3000 }
    puts "Created confirmed plan with #{gathering.attendance_summary[:attending]} attendees:"
    puts Rails.application.routes.url_helpers.nomikai_url(gathering, **url_options)
  end
end
