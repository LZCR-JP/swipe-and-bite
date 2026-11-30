require "uri"

namespace :demo do
  desc "Create or reset a local demo plan with restaurant candidates"
  task seed: :environment do
    abort "Demo data can only be seeded in development." unless Rails.env.development?

    host_email = ENV["DEMO_HOST_EMAIL"].to_s.strip.downcase
    abort "Set DEMO_HOST_EMAIL to an existing development account." if host_email.blank?

    host = User.find_by(email: host_email)
    abort "No development account found for #{host_email}. Create the account first." unless host

    demo_name = "Swipe & Bite Demo Plan"
    gathering = host.nomikais.find_by(name: demo_name)
    other_active_plan = host.nomikais.ongoing.where.not(id: gathering&.id).first
    if other_active_plan
      abort "This account already has another active plan. Finish or cancel it before seeding the demo."
    end

    gathering ||= host.nomikais.build
    gathering.assign_attributes(
      name: demo_name,
      area: "Shibuya",
      event_date: nil,
      group_size: 4,
      budget_per_person: 5_000,
      meal_period: "dinner",
      status: "open",
      decision_state: "pending",
      decision_round: 0,
      matches_found_at: Time.current,
      confirmed_at: nil
    )
    gathering.save!

    guest = nil
    candidates = [
      { place_id: "swipe-and-bite-demo-izakaya", name: "Demo Izakaya", category: "Izakaya", address: "Shibuya, Tokyo, Japan" },
      { place_id: "swipe-and-bite-demo-yakitori", name: "Demo Yakitori", category: "Yakitori restaurant", address: "Shibuya, Tokyo, Japan" },
      { place_id: "swipe-and-bite-demo-sushi", name: "Demo Sushi", category: "Sushi restaurant", address: "Shibuya, Tokyo, Japan" }
    ]

    gathering.with_lock do
      gathering.candidates.includes(:candidate_votes).each do |candidate|
        candidate.candidate_votes.delete_all
      end
      gathering.participants.update_all(attendance: nil, attendance_responded_at: nil)

      guest = gathering.participants.find_or_initialize_by(nickname: "Demo Guest", user_id: nil)
      guest.assign_attributes(
        completed_at: Time.current,
        attendance: nil,
        attendance_responded_at: nil,
        restrictions: [],
        non_drinker: false
      )
      guest.save!

      candidates.each_with_index do |attributes, index|
        maps_query = URI.encode_www_form_component("#{attributes[:name]}, Shibuya, Tokyo")
        venue = Venue.find_or_initialize_by(google_place_id: attributes[:place_id])
        venue.assign_attributes(
          name: attributes[:name],
          primary_type: attributes[:category],
          formatted_address: attributes[:address],
          google_maps_uri: "https://www.google.com/maps/search/?api=1&query=#{maps_query}",
          price_level: "PRICE_LEVEL_MODERATE"
        )
        venue.save!

        candidate = gathering.candidates.find_or_initialize_by(venue: venue)
        candidate.assign_attributes(
          rank: index + 1,
          score: 100 - (index * 10),
          reason: "Local demo option; no live restaurant search was used.",
          selected: index.zero?
        )
        candidate.save!
      end
    end

    puts "Seeded demo plan: #{Rails.application.routes.url_helpers.nomikai_path(gathering)}"
    puts "Confirm the selected demo restaurant, then open this guest link in a private window to submit an RSVP:"
    puts Rails.application.routes.url_helpers.participant_path(guest.token)
  end
end
