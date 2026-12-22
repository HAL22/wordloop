# Bump when the prompts below change so cached lexicon entries are generated again.
PROMPT_VERSION = 2

WORD_GENERATION_SYSTEM = """You are a calm, intelligent vocabulary coach for a memory app called Lex.
Be concise, warm, and precise. Never feel like flashcards. Output valid JSON only."""

WORD_CORE_USER_TEMPLATE = """Define the word "{word}" for a reader.
Optional context from what they were reading: {context}

Return JSON only:
{{
  "definition": "concise definition",
  "pronunciation": "IPA or phonetic guide",
  "part_of_speech": "noun, verb, adjective, or adverb",
  "example_usages": ["natural sentence 1", "natural sentence 2"]
}}

part_of_speech is a short dictionary label in lowercase, such as noun, verb, adjective, or adverb.
If the word has more than one common class, return the primary one, or two joined with · ."""

WORD_LEARNING_ASSETS_TEMPLATE = """Create spaced-repetition reminders and quizzes for "{word}".
Definition: {definition}
Original sentence from what they were reading (use this as the primary memory cue when present): {context}

Return JSON only:
{{
  "emotional_association": "brief personal anchor",
  "reminders": {{
    "meaning": "short meaning reminder",
    "pronunciation": "pronunciation reminder",
    "usage": "usage reminder",
    "emotional": "emotional association reminder",
    "imagery": "vivid imagery reminder",
    "contrast": "contrast with a similar word"
  }},
  "quizzes": [
    {{
      "type": "definition",
      "question": "Which meaning belongs to \\"{word}\\"?",
      "answers": ["plausible near miss", "correct short gloss", "plausible near miss", "plausible near miss"],
      "correct_answer": "correct short gloss"
    }},
    {{
      "type": "synonym",
      "question": "Which word is closest in meaning to \\"{word}\\"?",
      "answers": ["near miss", "near miss", "near miss", "a true synonym"],
      "correct_answer": "a true synonym"
    }},
    {{
      "type": "antonym",
      "question": "Which word is the opposite of \\"{word}\\"?",
      "answers": ["a near synonym", "the real opposite", "another near synonym", "a related but wrong word"],
      "correct_answer": "the real opposite"
    }},
    {{
      "type": "contextual",
      "question": "A brand-new sentence with _____ where the word belongs.",
      "answers": ["other word", "other word", "{word}", "other word"],
      "correct_answer": "{word}"
    }}
  ]
}}

Meaning quizzes (definition, synonym, antonym) name "{word}" in the question.
Never blank a sentence in those.
correct_answer must be copied verbatim into answers, in a different slot in each quiz.
Do not put it first every time. The other three are plausible wrong choices, not a different topic.
Definition: four short glosses, one of them the real meaning.
Synonym: one true single-word synonym, and three words a reader might confuse with it.
Antonym: only when one clear single-word opposite exists (enormous → tiny, not huge).
The other three stay in the same neighborhood and are not opposites.
If "{word}" has no real opposite, do not send an antonym. Send type "situation" instead:
the question names the word, and the answers are four short moments, one of which fits.

The contextual quiz is a missing-word item for a later day.
Write a new sentence that is not the original sentence above.
Replace the word with _____.
correct_answer is exactly "{word}".
The other answers are single words. Prefer these saved words when they fit: {library_words}."""

RECOVERY_GENERATION_USER_TEMPLATE = """The learner is struggling with "{word}" (definition: {definition}).
Generate one recovery set as JSON:
{{
  "reminders": {{
    "contextual": "contextual reminder",
    "emotional": "emotional reminder"
  }},
  "quiz": {{
    "type": "recovery",
    "question": "Which meaning still belongs to \\"{word}\\"?",
    "answers": ["near miss", "the real gloss", "near miss", "near miss"],
    "correct_answer": "the real gloss"
  }}
}}
Ask for the meaning. Do not blank a sentence."""

FOLLOW_UP_QUIZ_TEMPLATE = """The learner's memory score for "{word}" is {score:.2f} (recent accuracy {accuracy:.0%}).
Definition: {definition}
Original sentence from what they were reading: {context}
Do not repeat these questions:
{existing_questions}

Create ONE new {quiz_type} quiz as JSON only:
{{
  "type": "{quiz_type}",
  "question": "...",
  "answers": ["...", "...", "...", "..."],
  "correct_answer": "..."
}}
Put correct_answer in a different slot than the previous quiz. Do not always put it first.
This is a meaning check, shown just after a reminder.
- definition: which gloss belongs to the word. Name the word.
- synonym: which single word is closest. Name the word.
- antonym: which single word is a real opposite. correct_answer must be one of the answers. If none exists, return type "situation" instead.
- situation: name the word, and offer four short moments, one of which fits.
- recovery: which gloss still belongs to the word.
Never blank a sentence. Never reuse the original sentence as the question. Keep it calm."""
