# Member matching suggestions

The app's matching suggestions are deterministic and explainable. Do not add a
runtime AI model, external matching service, or backend agent for this feature.

Suggestions are limited to members of the authenticated user's current group,
or profiles available through a valid, active invite preview. Sort profiles by
their arithmetic mean of valid 1-5 star ratings, highest first;
break ties by rating count, highest first, and then display name alphabetically.
Show the average and number of ratings together. Members with no ratings appear
last and are labeled as unrated, not assigned a zero-star score.

Show the member's display name and group role as profile context. The current
profile model has no declared role preferences, so role is not a compatibility
score and the app must not claim personal fit or predict behavior. Invited users
may see only these profile fields and aggregate scores before joining. Ratings
are peer opinions, not verified measures of safety, skill, or character. Do not
use sensitive attributes or infer traits from a name, role, or rating.

Each authenticated group member may submit one 1-5 star rating per teammate and
may update their own rating. Self-ratings are forbidden. Store individual votes
in a private ratings subcollection and update the rated profile's aggregate total
and count atomically. Firestore rules must verify those aggregate changes against
the vote write; never trust client-written aggregate fields by themselves.

# Task effort suggestions

Suggest a 1-5 effort score with deterministic title-keyword rules, not an AI
service. Use 1 for simple chores such as taking out trash, 2 for routine chores
such as dishes or laundry, 3 when no specific keyword matches, 4 for focused
cleaning such as the kitchen or bathroom, and 5 for explicitly deep or heavy
work. Apply the most demanding matching category first.

Always label the value as a suggestion and let the person creating the task
accept or change it before saving. Store the selected integer in the shared
Firestore task as `effortPoints`; never present the score as an objective
measure of a person's effort or contribution.
