# Swipe & Bite

**Where should we eat? Swipe, and let AI pick a restaurant the whole group agrees on.**

🔗 **Live app:** [swipeandbite.site](https://www.swipeandbite.site)

<p>
  <img width="250" alt="Swipe & Bite screenshot 1" src="https://github.com/user-attachments/assets/71c7721d-7b97-42bb-8bc8-4455b1b1ac3e" />
  <img width="250" alt="Swipe & Bite screenshot 2" src="https://github.com/user-attachments/assets/e03565cb-5f05-474f-8447-eab5952f278c" />
  <img width="250" alt="Swipe & Bite screenshot 3" src="https://github.com/user-attachments/assets/07305425-028f-45e9-b2ac-fae8c858be86" />
</p>

## The problem

Choosing a restaurant for a group takes forever: everyone has a different budget, diet and taste, and nobody wants to decide.

## How it works

1. **The host creates a plan:** area or map pin, lunch or dinner, budget per person and group size.
2. **Guests join with no account:** a 4-digit code, a share link or a QR code.
3. **Everyone swipes** on food and atmosphere photos, then adds dietary restrictions and availability.
4. **AI finds real restaurants:** the app turns the group's swipes into a Google Places search and ranks the results.
5. **The host picks one, guests vote,** and the host confirms the plan.

Every screen updates live as people join, swipe and vote.

## How the AI works

- `NomikaiPreferenceSummary` combines everyone's swipes, budgets and dietary needs into one summary.
- `RestaurantSearchIntent` asks an LLM to turn that summary into a Japanese Google Places search phrase.
- `RestaurantRanker` asks the LLM to rank the real results, and to return only a JSON array of indexes.
- The app **validates the AI's answer** (every index exactly once). If the answer is invalid or the API fails, it falls back to Google's original order, so the group always gets results.

## Tech stack

- **Backend:** Ruby on Rails 8.1, PostgreSQL
- **Frontend:** Hotwire (Turbo, Stimulus), Bootstrap, SCSS
- **Real-time:** Turbo Streams over Action Cable (Solid Cable), with a polling fallback
- **AI:** RubyLLM (OpenAI API)
- **APIs:** Google Places API, Google Maps JavaScript API
- **Auth:** Devise for hosts; secure tokens for guests
- **Other:** rqrcode (QR invites), Cloudinary (images), Heroku (deployment)

## Team

Built in two weeks at Le Wagon Tokyo (Nov–Dec 2026) by a team of three:

- **Lance Roraldo, lead developer:** data model, AI pipeline, real-time updates, QR invites, voting, deployment
- **Lucas Kusamoto:** mobile UI redesign, AI recommendation accuracy, vibe photo matching, event scheduling
- **Lucas Nepomuceno:** forms, swipe tutorial, status badges, login pages

## Run it locally

Requirements: Ruby 3.3.5, PostgreSQL.

```bash
git clone https://github.com/LZCR-JP/swipe-and-bite.git
cd swipe-and-bite
bundle install
bin/rails db:prepare
bin/rails db:seed
bin/dev
```

Create a `.env` file with your own keys:

```
OPENAI_API_KEY=your_key
GOOGLE_MAPS_API_KEY=your_key
GOOGLE_MAPS_BROWSER_KEY=your_key
```

Run the tests:

```bash
bin/rails test
```

## Demo without live restaurant search

Use the local demo seed task to create a plan with a selected restaurant and alternatives. It does not call Google Places. See [the demo guide](docs/demo.md) for setup and the host-to-guest confirmation walkthrough.

© 2026 Lance Roraldo, Lucas Kusamoto, Lucas Nepomuceno. All rights reserved. This code is shared for portfolio viewing only.
