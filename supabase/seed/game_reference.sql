-- Stats, classes, ranks, settings, tutorial quests. Safe to re-run (upserts).

insert into public.stat_defs (code, name, description, sort_order, is_public, ladder_weight) values
  ('STR','Strength',    'Gym and strength training',                 1, true, 1.0),
  ('INT','Intelligence','Study, reading and learning',               2, true, 1.0),
  ('DIS','Discipline',  'Waking on time, focus, beating bad habits', 3, true, 1.0),
  ('WIS','Wisdom',      'Journaling, reflection, patience',          4, true, 1.0),
  ('AGI','Agility',     'Cardio, sports and movement',               5, true, 0.6),
  ('VIT','Vitality',    'Sleep, food and water',                     6, true, 0.6),
  ('CHA','Charisma',    'People, kindness and confidence',           7, true, 0.6),
  ('WLT','Wealth',      'Earning, saving and money skills',          8, true, 0.6),
  ('CRF','Craft',       'Building, coding, art and making things',   9, true, 0.6),
  ('BAL','Balance',     'Hidden. Unlocks when every stat reaches C', 10, false, 0)
on conflict (code) do update set name = excluded.name, description = excluded.description,
  sort_order = excluded.sort_order, is_public = excluded.is_public, ladder_weight = excluded.ladder_weight;

insert into public.rank_thresholds (rank, min_level, sort_order) values
  ('E', 1, 1), ('D', 5, 2), ('C', 15, 3), ('B', 30, 4), ('A', 50, 5), ('S', 75, 6)
on conflict (rank) do update set min_level = excluded.min_level, sort_order = excluded.sort_order;

insert into public.app_settings (key, value) values
  ('daily_xp_cap', '1500'), ('crit_chance', '0.10')
on conflict (key) do nothing;

-- Classes: one for every pair of public stats (stat_a comes first in sort order).
insert into public.classes (code, name, stat_a, stat_b, description) values
  ('battlemage','Battlemage','STR','INT','Strong body, sharp mind.'),
  ('warlord','Warlord','STR','DIS','Iron body, iron will.'),
  ('paladin','Paladin','STR','WIS','Strength guided by reflection.'),
  ('vanguard','Vanguard','STR','AGI','First in, fastest out.'),
  ('juggernaut','Juggernaut','STR','VIT','Unstoppable and well rested.'),
  ('champion','Champion','STR','CHA','Strong and inspiring.'),
  ('mercenary','Mercenary','STR','WLT','Power that pays.'),
  ('forgemaster','Forgemaster','STR','CRF','Builds with hands and heart.'),
  ('strategist','Strategist','INT','DIS','Plans well, follows through.'),
  ('sage','Sage','INT','WIS','Knowledge turned into wisdom.'),
  ('tactician','Tactician','INT','AGI','Thinks fast, moves faster.'),
  ('alchemist','Alchemist','INT','VIT','Studies the body and the mind.'),
  ('diplomat','Diplomat','INT','CHA','Wins with words and ideas.'),
  ('magnate','Magnate','INT','WLT','Smart with knowledge and money.'),
  ('artificer','Artificer','INT','CRF','Invents what others only imagine.'),
  ('ascetic','Ascetic','DIS','WIS','Masters desire, sees clearly.'),
  ('ranger','Ranger','DIS','AGI','Out the door every morning.'),
  ('sentinel','Sentinel','DIS','VIT','Steady, rested, always ready.'),
  ('commander','Commander','DIS','CHA','Leads by example.'),
  ('steward','Steward','DIS','WLT','Guards every rupee and every hour.'),
  ('artisan','Artisan','DIS','CRF','Daily practice, finished work.'),
  ('monk','Monk','WIS','AGI','Calm mind, light feet.'),
  ('healer','Healer','WIS','VIT','Cares for body and soul.'),
  ('oracle','Oracle','WIS','CHA','Others come to you for advice.'),
  ('vizier','Vizier','WIS','WLT','Wise counsel, wise spending.'),
  ('scribe','Scribe','WIS','CRF','Turns thoughts into creations.'),
  ('wayfarer','Wayfarer','AGI','VIT','Endless energy, endless road.'),
  ('duelist','Duelist','AGI','CHA','Quick on the field and in conversation.'),
  ('rogue','Rogue','AGI','WLT','Fast hands, full pockets.'),
  ('trickster','Trickster','AGI','CRF','Nimble and inventive.'),
  ('bard','Bard','VIT','CHA','Brings energy to every gathering.'),
  ('patron','Patron','VIT','WLT','Healthy, steady and generous.'),
  ('druid','Druid','VIT','CRF','Grows things that last.'),
  ('tycoon','Tycoon','CHA','WLT','Makes deals and friends.'),
  ('maestro','Maestro','CHA','CRF','Creates and performs.'),
  ('architect','Architect','WLT','CRF','Builds things that are worth something.')
on conflict (code) do update set name = excluded.name, stat_a = excluded.stat_a,
  stat_b = excluded.stat_b, description = excluded.description;

insert into public.tutorial_quests (code, stat_code, xp, title, subtitle, sort_order) values
  ('water',  'VIT', 100, 'Drink a glass of water',        'Pani ka ek glass piyo. 30 seconds.', 1),
  ('pushups','STR', 100, 'Do 5 pushups',                  'Knee pushups count too.', 2),
  ('desk',   'DIS', 100, 'Clear your desk or bed',        '2 minutes. Saaf jagah, saaf dimagh.', 3),
  ('page',   'INT', 100, 'Read one page of any book',     'Just one page. Start small.', 4),
  ('breath', 'WIS', 100, 'Take 10 slow breaths',          'Then name one thing you are grateful for.', 5)
on conflict (code) do update set stat_code = excluded.stat_code, xp = excluded.xp,
  title = excluded.title, subtitle = excluded.subtitle, sort_order = excluded.sort_order;
