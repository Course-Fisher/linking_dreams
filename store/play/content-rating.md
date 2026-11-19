# Content rating (IARC questionnaire)

Category to select: **Reference, News, or Educational**

| Question | Answer | Why |
| --- | --- | --- |
| Violence, blood, sexual content, nudity | No | Language-learning course content only |
| Profanity or crude humour | No | — |
| Controlled substances (drugs, alcohol, tobacco) | No | — |
| Gambling / simulated gambling | No | — |
| Horror or fear themes | No | — |
| **Does the app allow users to interact or exchange content?** | **YES** | Course forum, class chat, and course reviews all ship (`feature/forum`, `feature/chat`, `feature/course/cubit/reviews_cubit.dart`) |
| Can users share their personal information with others? | Yes | Forum and chat are free-text; a user could post anything |
| Does the app share the user's current location? | No | No location permission |
| Do users interact with strangers / is there open user-to-user comms? | Yes — scoped to enrolled learners and instructors of the same course, not open to the public |
| Digital purchases | **Yes** | Course and bundle enrolment |
| Unrestricted internet access (in-app browser) | Yes | `webview_flutter` opens course links and the instructor signup page |

## Answering "yes" to user interaction has consequences

Play requires apps with user-generated content to provide an in-app way to
**report objectionable content** and a moderation process.

You have this for the forum — `ForumThreadCubit.reportPost` is wired to a report
action in `forum_thread_screen.dart`, and the backend emits a `forum_moderated`
notification. Good.

**Verify before submitting:** the class **chat** and course **reviews** also need
a report path. Confirm those exist; if they do not, add them or the listing is
exposed to a UGC-policy takedown even after approval.
