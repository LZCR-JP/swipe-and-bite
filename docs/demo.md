# Local demo without Google Places

The `demo:seed` task creates or resets a local plan with restaurant candidates already saved in the database. It is limited to the development environment and does not call Google Places or the language model.

## Prepare the demo

1. Start the app and sign in with an existing development account.
2. In a terminal, run the seed task with that account's email:

   ```sh
   DEMO_HOST_EMAIL=you@example.com bin/rails demo:seed
   ```

   If the account already has a different active plan, finish or cancel that plan first.

3. Open the printed host plan path while signed in. The selected demo restaurant and alternative options are ready to review.

## Show confirmation

1. On the host plan page, confirm the selected demo restaurant.
2. Copy the guest path printed by the task and open it in a private browser window, or sign out before opening it.
3. Check the confirmed restaurant as the guest and the crew list as the host. No further response is required.

The task can be run again to reset the demo plan to its starting state, clear demo votes, and reuse the same plan, guest, and venues.
