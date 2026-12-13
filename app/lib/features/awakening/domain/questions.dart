/// Awakening assessment. Each answer is scored 0–3 on the server
/// (`complete_awakening`), which maps question codes to stats.
class AwakeningQuestion {
  const AwakeningQuestion(this.code, this.stat, this.text, this.options);
  final String code, stat, text;
  final List<String> options; // index = score 0..3
}

const awakeningQuestions = [
  AwakeningQuestion('pushups', 'STR', 'How many pushups can you do in one go?',
      ['0 – 5', '6 – 15', '16 – 30', '31 or more']),
  AwakeningQuestion('workouts', 'STR', 'How often do you work out (gym or home)?',
      ['Never', '1 – 2 days a week', '3 – 4 days a week', '5+ days a week']),
  AwakeningQuestion('cardio', 'AGI', 'Running, 30-min walks, cricket, football or any sport?',
      ['Rarely', '1 – 2 times a week', '3 – 4 times a week', 'Almost every day']),
  AwakeningQuestion('reading', 'INT', 'How much do you read books? (Social media doesn\'t count.)',
      ['Almost never', 'A few pages a week', '1 – 2 hours a week', '3+ hours a week']),
  AwakeningQuestion('study', 'INT', 'Focused study or learning per day?',
      ['Under 1 hour', '1 – 2 hours', '3 – 4 hours', '5+ hours']),
  AwakeningQuestion('sleep', 'VIT', 'How is your sleep?',
      ['Under 5 hours or random', '5 – 6 hours', '7 – 8 hours, irregular times', '7 – 8 hours, same time daily']),
  AwakeningQuestion('screen', 'DIS', 'Scrolling / social media time per day? Be honest.',
      ['6+ hours', '4 – 6 hours', '2 – 4 hours', 'Under 2 hours']),
  AwakeningQuestion('wake', 'DIS', 'Do you wake up at a set time?',
      ['No, it\'s random', 'Sometimes', 'Most days', 'Every day, even weekends']),
  AwakeningQuestion('journal', 'WIS', 'Do you journal or reflect on your day?',
      ['Never', 'Once in a while', 'Weekly', 'Daily']),
  AwakeningQuestion('social', 'CHA', 'How easily do you start conversations or meet new people?',
      ['Very hard for me', 'Only with friends', 'Fairly easy', 'I enjoy it']),
  AwakeningQuestion('money', 'WLT', 'Do you manage your money?',
      ['Not at all', 'I track spending sometimes', 'I budget and save', 'I budget, save and earn extra']),
  AwakeningQuestion('create', 'CRF', 'How often do you make things? (Code, art, writing, crafts, music…)',
      ['Never', 'Once a month', 'Weekly', 'Almost daily']),
];

const mainGoals = [
  'Get fit and strong',
  'Study hard and build my career',
  'Stop procrastinating and doomscrolling',
  'Build discipline and a daily routine',
  'Earn and save more money',
  'Become a better person',
];
