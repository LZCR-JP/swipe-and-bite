module ParticipantBadgeHelper
  BADGE_SIZES = %i[sm md lg].freeze

  # Renders the enamel-pin avatar for someone in a plan.
  #
  #   participant_badge(@nomikai, participant)            # a guest (or the host's participant record)
  #   participant_badge(@nomikai, host: true, size: :lg)   # the host, even before they have a participant record
  #
  # size: :sm (28px), :md (36px), :lg (44px). fill: true makes it fill its container instead.
  # name: shown as a tooltip. Badges are decorative (aria-hidden) by default because the name
  # is printed next to them; pass decorative: false to expose "<name>'s badge" to screen readers.
  def participant_badge(nomikai, participant = nil, host: false, name: nil, size: :md, fill: false, decorative: true, html_class: nil)
    slot = host ? ParticipantBadge::HOST_SLOT : participant_badge_slot(nomikai, participant)
    name ||= host ? nomikai.host_name : participant&.nickname
    render "shared/participant_badge",
           badge: ParticipantBadge.for_slot(nomikai.id, slot),
           size: BADGE_SIZES.include?(size) ? size : :md,
           fill: fill, name: name, decorative: decorative, extra_class: html_class
  end

  def participant_badge_emblem(food)
    tag.svg(PARTICIPANT_BADGE_EMBLEMS.fetch(food).html_safe, # trusted constant markup
            viewBox: "0 0 64 64", xmlns: "http://www.w3.org/2000/svg", focusable: "false", aria: { hidden: true })
  end

  private

  # One query per plan per request, shared by every badge on the page.
  def participant_badge_slot(nomikai, participant)
    @participant_badge_slots ||= {}
    slots = (@participant_badge_slots[nomikai.id] ||= ParticipantBadge.slots_for(nomikai))
    slots.fetch(participant.id) do
      # Joined during this request: rebuild once so the new person gets their real slot.
      (@participant_badge_slots[nomikai.id] = ParticipantBadge.slots_for(nomikai)).fetch(participant.id)
    end
  end

  # 64×64 emblems. `pm` = raised metal outline, `pt` = fine metal line, `ph` = shows the enamel through.
  PARTICIPANT_BADGE_EMBLEMS = {
    "pizza" => <<~SVG,
      <path class="pm" fill="#F4C95D" d="M15 18Q32 12 49 18L32 55Z"/>
      <path class="pm" fill="#D98E3F" d="M12 15Q32 7 52 15L49.5 20.5Q32 14 14.5 20.5Z"/>
      <circle class="pt" fill="#C8372D" cx="26" cy="27" r="4"/>
      <circle class="pt" fill="#C8372D" cx="38" cy="27" r="4"/>
      <circle class="pt" fill="#C8372D" cx="32" cy="40" r="3.6"/>
      <circle fill="#6DB04A" cx="32" cy="30" r="1.4"/>
    SVG
    "croissant" => <<~SVG,
      <path class="pm" fill="#C98A3F" d="M7 43Q8 31 18 27L22 39Q13 39 7 43Z"/>
      <path class="pm" fill="#C98A3F" d="M57 43Q56 31 46 27L42 39Q51 39 57 43Z"/>
      <path class="pm" fill="#E2A95A" d="M18 27Q22 21 27 20L29 40Q25 39 22 39Z"/>
      <path class="pm" fill="#E2A95A" d="M46 27Q42 21 37 20L35 40Q39 39 42 39Z"/>
      <path class="pm" fill="#F2C77E" d="M27 20Q32 17 37 20L35 40Q32 41 29 40Z"/>
      <path fill="none" stroke="#fff" stroke-opacity=".55" stroke-width="1.4" stroke-linecap="round" d="M30 23Q32 21.5 34 23"/>
    SVG
    "sushi" => <<~SVG,
      <circle class="pm" fill="#1F2B26" cx="32" cy="32" r="20"/>
      <circle fill="#FBF8F1" cx="32" cy="32" r="15.5"/>
      <path class="pt" fill="#F28C5E" d="M32 23.5Q40.5 25 39.5 33Q38 40.5 30.5 39.5Q23.5 38 24.5 31Q25.5 24.5 32 23.5Z"/>
      <path fill="none" stroke="#FFD9C4" stroke-width="1.3" stroke-linecap="round" d="M28 28Q32 30 36 28M27.5 33Q32 35 36.5 33"/>
      <path class="pt" fill="#7DB65A" d="M36 37L40 35.5L39.5 40Z"/>
    SVG
    "ramen" => <<~SVG,
      <path class="pm" fill="none" d="M37 7L28 30M45 9L33 30"/>
      <path fill="none" stroke="#F6D77A" stroke-width="2" stroke-linecap="round" d="M18 31Q22 25 26 31Q30 37 34 31Q38 25 42 31Q44 34 46 31"/>
      <ellipse class="pt" fill="#FFF7E6" cx="21" cy="28.5" rx="6" ry="5"/>
      <circle fill="#F2A93B" cx="21" cy="28.5" r="2.4"/>
      <path class="pm" fill="#B8322A" d="M10 31H54Q53 49 32 50Q11 49 10 31Z"/>
      <path fill="none" stroke="#F4E3C3" stroke-width="1.6" stroke-dasharray="3 2.4" d="M13.5 38H50.5"/>
      <path class="pm" fill="#8E241D" d="M24 50H40L38 55H26Z"/>
    SVG
    "espresso" => <<~SVG,
      <path class="pt" fill="none" d="M27 7Q24 11 27 15Q30 19 27 23M35 7Q32 11 35 15Q38 19 35 23"/>
      <ellipse class="pm" fill="#F4EFE6" cx="31" cy="50" rx="21" ry="4.5"/>
      <path class="pm" fill="none" d="M43 32Q52 32 51 38.5Q50 44 42 43"/>
      <path class="pm" fill="#F4EFE6" d="M17 28H45V37Q45 49 31 49Q17 49 17 37Z"/>
      <ellipse class="pt" fill="#5B3420" cx="31" cy="28.5" rx="13" ry="2.8"/>
    SVG
    "wine" => <<~SVG,
      <path fill="#7A1631" d="M21.6 19H42.4Q43.6 30 32 33.4Q20.4 30 21.6 19Z"/>
      <path class="pm" fill="#FFFFFF" fill-opacity=".16" d="M21 8H43Q46 30 32 35Q18 30 21 8Z"/>
      <path class="pm" fill="none" d="M32 35V51"/>
      <path class="pm" fill="#FFFFFF" fill-opacity=".2" d="M21 55Q32 48 43 55Z"/>
      <path fill="none" stroke="#fff" stroke-opacity=".65" stroke-width="1.6" stroke-linecap="round" d="M25 12Q24.5 19 26 24"/>
    SVG
    "burger" => <<~SVG,
      <path class="pt" fill="#6DB04A" d="M11 31Q14 35 17.5 31.5Q21 35 24.5 31.5Q28 35 32 31.5Q36 35 39.5 31.5Q43 35 46.5 31.5Q50 35 53 31Z"/>
      <rect class="pm" fill="#6B3A22" x="12" y="35" width="40" height="8" rx="4"/>
      <path class="pt" fill="#F7C531" d="M13 35.5H51L47 39L42 36.8L36 41L30 36.8L24 40L18 36.8Z"/>
      <path class="pm" fill="#E0A04E" d="M13 30Q13 14 32 14Q51 14 51 30Z"/>
      <g fill="#FFF3D6"><ellipse cx="25" cy="21" rx="1.7" ry="1"/><ellipse cx="32" cy="18.5" rx="1.7" ry="1"/><ellipse cx="39" cy="21" rx="1.7" ry="1"/><ellipse cx="28.5" cy="25" rx="1.7" ry="1"/><ellipse cx="35.5" cy="25" rx="1.7" ry="1"/></g>
      <path class="pm" fill="#E0A04E" d="M13 45H51Q51 52 44 52H20Q13 52 13 45Z"/>
    SVG
    "taco" => <<~SVG,
      <path class="pt" fill="#6DB04A" d="M12 30Q13 22 20 21Q23 15 30 17Q34 13 39 17Q45 16 46 22Q52 23 52 30Z"/>
      <circle class="pt" fill="#D2402F" cx="22" cy="23" r="3"/>
      <circle class="pt" fill="#D2402F" cx="41" cy="23" r="3"/>
      <circle class="pt" fill="#F2E6C9" cx="31.5" cy="20" r="2.6"/>
      <path class="pm" fill="#F1C25A" d="M8 28A24 22 0 0 0 56 28Z"/>
      <path class="pt" fill="none" d="M15 33A17.5 14 0 0 0 49 33"/>
      <g fill="#C98A3F"><circle cx="24" cy="40" r="1.1"/><circle cx="32" cy="43" r="1.1"/><circle cx="40" cy="40" r="1.1"/></g>
    SVG
    "avocado" => <<~SVG,
      <path class="pm" fill="#2F5A2C" d="M32 7C42 7 45 21 47.5 31C51.5 45 44 57 32 57C20 57 12.5 45 16.5 31C19 21 22 7 32 7Z"/>
      <path fill="#C7DD74" d="M32 12C39.5 12 41.5 23 43.5 32C46.5 43.5 40.5 52 32 52C23.5 52 17.5 43.5 20.5 32C22.5 23 24.5 12 32 12Z"/>
      <path fill="#E7EFA8" fill-opacity=".75" d="M32 15.5C36.5 15.5 38 22 39.5 29Q32 26.5 24.5 29C26 22 27.5 15.5 32 15.5Z"/>
      <circle class="pm" fill="#8A552B" cx="32" cy="38" r="8"/>
      <circle fill="#fff" fill-opacity=".35" cx="29.2" cy="35.2" r="2.2"/>
    SVG
    "dumpling" => <<~SVG,
      <path class="pm" fill="#F6ECDA" d="M8 42Q10 22 32 20Q54 22 56 42Q32 50 8 42Z"/>
      <path class="pt" fill="none" d="M20 25.5Q22 31 20 36M26 22.3Q28 28 26 34M32 21V33M38 22.3Q36 28 38 34M44 25.5Q42 31 44 36"/>
      <path fill="#D99A4E" d="M11 43.4Q32 50.5 53 43.4Q51 47.5 32 48.8Q13 47.5 11 43.4Z"/>
      <path fill="none" stroke="#fff" stroke-opacity=".7" stroke-width="1.5" stroke-linecap="round" d="M15 37Q16 30 21 27"/>
    SVG
    "cupcake" => <<~SVG,
      <path class="pm" fill="#E57FA8" d="M19 35H45L41 55H23Z"/>
      <path class="pt" fill="none" d="M26 35L27.5 55M32 35V55M38 35L36.5 55"/>
      <path class="pm" fill="#FCEFF4" d="M15 36Q13 28 21 27Q20 19 28 19Q30 12 36 14Q42 16 41 21Q50 22 48 30Q52 33 49 36Z"/>
      <g stroke-width="1.8" stroke-linecap="round"><path stroke="#6DC2E8" d="M22 31l2-1.5"/><path stroke="#F7C531" d="M31 26l1.5 1.5"/><path stroke="#E57FA8" d="M40 29l2 .5"/><path stroke="#6DB04A" d="M29 32l-1 1.6"/></g>
      <path class="pt" fill="none" d="M35 8Q37 3.5 41 3.5"/>
      <circle class="pm" fill="#C8202F" cx="35" cy="11.5" r="4"/>
    SVG
    "cutlery" => <<~SVG,
      <circle class="pt" fill="#FFFFFF" fill-opacity=".1" cx="32" cy="32" r="21"/>
      <g transform="rotate(-38 32 32)"><path class="pm" fill="none" d="M27 7V17M32 7V17M37 7V17M27 17Q27 23 32 23Q37 23 37 17M32 23V57"/></g>
      <g transform="rotate(38 32 32)"><path class="pm" fill="#E9EEF2" d="M30 7Q38 11 36.5 31H30Z"/><rect class="pm" fill="#5A3A28" x="29.5" y="33" width="5.5" height="23" rx="2.7"/></g>
    SVG
    "onigiri" => <<~SVG,
      <path class="pm" fill="#FBF8F1" d="M32 10Q36 10 39 15L52 40Q55 48 47 50H17Q9 48 12 40L25 15Q28 10 32 10Z"/>
      <rect class="pt" fill="#1F2B26" x="24" y="34" width="16" height="16" rx="1.5"/>
      <g fill="#C9C3B3"><ellipse cx="28" cy="22" rx="1.4" ry=".8"/><ellipse cx="36" cy="24" rx="1.4" ry=".8"/><ellipse cx="31" cy="28" rx="1.4" ry=".8"/><ellipse cx="22" cy="31" rx="1.4" ry=".8"/><ellipse cx="42" cy="31" rx="1.4" ry=".8"/></g>
    SVG
    "donut" => <<~SVG,
      <circle class="pm" fill="#D99A4E" cx="32" cy="32" r="21"/>
      <path class="pt" fill="#F08DB4" d="M32 14Q41 13 46 20Q52 24 50 31Q53 38 47 43Q44 50 36 49Q31 52 26 49Q18 49 16 42Q11 37 14 31Q12 23 19 19Q24 13 32 14Z"/>
      <g stroke-width="2" stroke-linecap="round"><path stroke="#FFFFFF" d="M24 22l3-1"/><path stroke="#6DC2E8" d="M38 20l2 2"/><path stroke="#F7C531" d="M44 31l1 3"/><path stroke="#FFFFFF" d="M40 42l-3 1"/><path stroke="#6DC2E8" d="M24 41l-2-2"/><path stroke="#F7C531" d="M19 30l1-3"/></g>
      <circle class="pm ph" cx="32" cy="32" r="6"/>
    SVG
  }.freeze
end
