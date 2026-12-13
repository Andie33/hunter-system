-- Titles, cosmetics and dungeons. Safe to re-run (upserts). Original names only.
insert into public.titles (code, name, description, xp_mult, stat_code, rule, rule_value, rule_ref, sort_order) values
('area_champion','Area Champion','Your area won a monthly area war.',1.02,null,'award',0,null,60),
('first_awakened','First Awakened','One of the first 1,000 Hunters.',1.02,null,'launch',1000,null,1),
('founding_hunter','Founding Hunter','Here from the very start. Comes with the founder frame.',1.02,null,'launch',1000,null,2),
('unbroken','Unbroken','Reach a 7-day streak.',1.02,'DIS','best_streak',7,null,10),
('iron_will','Iron Will','Reach a 30-day streak.',1.05,'DIS','best_streak',30,null,11),
('delay_slayer','Delay Slayer','Defeat your first procrastination boss.',1.03,'DIS','bosses',1,null,20),
('bane_of_later','Bane of Later','Defeat 5 procrastination bosses.',1.03,null,'bosses',5,null,21),
('gate_diver','Gate Diver','Clear your first dungeon.',1.02,null,'dungeons',1,null,30),
('rising_hunter','Rising Hunter','Reach Hunter Level 10.',1.02,null,'hunter_level',10,null,40),
('seasoned_hunter','Seasoned Hunter','Reach Hunter Level 25.',1.03,null,'hunter_level',25,null,41),
('iron_pilgrim','Iron Pilgrim','Log 20 workouts.',1.03,'STR','workouts',20,null,50),
('page_turner','Page Turner','Read 500 pages.',1.03,'INT','pages',500,null,51),
('deep_diver','Deep Diver','1,000 minutes of focus.',1.03,'INT','focus_min',1000,null,52),
('inner_voice','Inner Voice','30 verified journal entries.',1.03,'WIS','journals',30,null,53),
('sweet_tooth_slayer','Sweet Tooth Slayer','Clear the No-Sugar Hollow.',1.05,'VIT','dungeon',0,'no_sugar',60),
('code_monk','Code Monk','Clear the 30-day Coding Spire.',1.05,'CRF','dungeon',0,'coding_30',61),
('dawn_walker','Dawn Walker','Clear the Early Riser Crypt.',1.05,'DIS','dungeon',0,'early_riser',62),
('tower_scholar','Tower Scholar','Clear the Reading Tower.',1.05,'INT','dungeon',0,'reading_tower',63),
('gauntlet_breaker','Gauntlet Breaker','Clear the Pushup Gauntlet.',1.05,'STR','dungeon',0,'pushup_gauntlet',64),
('unplugged','Unplugged','Clear the Phone-free Evenings dungeon.',1.03,'DIS','dungeon',0,'phone_free',65),
('grateful_heart','Grateful Heart','Clear the Gratitude Grotto.',1.05,'WIS','dungeon',0,'gratitude',66),
('early_bird_runner','Trail Runner','Clear the Morning Run Ridge.',1.05,'AGI','dungeon',0,'morning_run',67),
('coin_keeper','Coin Keeper','Clear the No-Spend Vault.',1.05,'WLT','dungeon',0,'no_spend',68)
on conflict (code) do update set name = excluded.name, description = excluded.description, xp_mult = excluded.xp_mult,
  stat_code = excluded.stat_code, rule = excluded.rule, rule_value = excluded.rule_value, rule_ref = excluded.rule_ref,
  sort_order = excluded.sort_order;

insert into public.dungeons (code, name, description, stat_code, floors, daily_task, boss_task, floor_xp, reward_xp, title_code, min_rank, sort_order) values
('no_sugar','No-Sugar Hollow','7 days without added sugar or sweets.','VIT',7,'No sweets, mithai or sugary drinks today.','Final day: also cook or choose one fully healthy meal.',40,300,'sweet_tooth_slayer','E',1),
('early_riser','Early Riser Crypt','7 mornings up before your wake time.','DIS',7,'Up before your wake time, out of bed within 5 minutes.','Final day: up 30 minutes earlier than usual.',40,300,'dawn_walker','E',2),
('pushup_gauntlet','Pushup Gauntlet','10 days of pushups, a little more each day.','STR',10,'Pushups: floor number x 5 (knees fine).','Final day: 100 pushups across the day.',40,400,'gauntlet_breaker','E',3),
('gratitude','Gratitude Grotto','7 days of writing 3 things you are grateful for.','WIS',7,'Write 3 things you are grateful for.','Final day: thank someone in person or by message.',35,250,'grateful_heart','E',4),
('phone_free','Phone-free Evenings','5 evenings with no phone after 10 pm.','DIS',5,'Phone away from 10 pm until morning.','Final night: phone outside the bedroom.',45,250,'unplugged','E',5),
('reading_tower','Reading Tower','14 days, at least 10 pages a day.','INT',14,'Read at least 10 pages.','Final day: finish a chapter and write a 3-line summary.',40,500,'tower_scholar','D',6),
('morning_run','Morning Run Ridge','10 days of a morning walk or run.','AGI',10,'At least 15 minutes walking or running before noon.','Final day: your longest run or walk yet.',40,400,'early_bird_runner','D',7),
('no_spend','No-Spend Vault','7 days with no unplanned spending.','WLT',7,'No impulse buys. Needs only.','Final day: write down what you saved and where it goes.',40,300,'coin_keeper','D',8),
('coding_30','Coding Spire','30 days of building something, 30+ minutes a day.','CRF',30,'Build, code or create for 30+ minutes.','Final day: ship it or show someone.',35,1000,'code_monk','C',9)
on conflict (code) do update set name = excluded.name, description = excluded.description, stat_code = excluded.stat_code,
  floors = excluded.floors, daily_task = excluded.daily_task, boss_task = excluded.boss_task, floor_xp = excluded.floor_xp,
  reward_xp = excluded.reward_xp, title_code = excluded.title_code, min_rank = excluded.min_rank, sort_order = excluded.sort_order;

insert into public.cosmetics (code, slot, name, rarity, min_rank, color, sort_order) values
-- skin tones
('skin_1','skin','Tone 1','basic','E','#F1C9A5',1),('skin_2','skin','Tone 2','basic','E','#DDA97C',2),
('skin_3','skin','Tone 3','basic','E','#C08A5B',3),('skin_4','skin','Tone 4','basic','E','#9A6A43',4),
('skin_5','skin','Tone 5','basic','E','#6E4A2F',5),
-- hair
('hair_none','hair','Bald','basic','E',null,0),('hair_short','hair','Short','basic','E',null,1),
('hair_buzz','hair','Buzz cut','basic','E',null,2),('hair_long','hair','Long','basic','E',null,3),
('hair_curly','hair','Curly','basic','E',null,4),('hair_bun','hair','Bun','common','E',null,5),
('hair_spiky','hair','Spiky','common','E',null,6),('hair_swept','hair','Swept back','rare','E',null,7),
-- hair colours
('hc_black','hair_color','Black','basic','E','#1B1B1F',1),('hc_brown','hair_color','Brown','basic','E','#4A2F1E',2),
('hc_auburn','hair_color','Auburn','common','E','#7A3A1E',3),('hc_grey','hair_color','Grey','common','E','#8C8C93',4),
('hc_silver','hair_color','Silver','rare','E','#D9E2EC',5),('hc_crimson','hair_color','Crimson','epic','C','#B3123A',6),
('hc_azure','hair_color','Azure','epic','C','#2F8CFF',7),
-- beard
('beard_none','beard','None','basic','E',null,0),('beard_stubble','beard','Stubble','basic','E',null,1),
('beard_short','beard','Short beard','basic','E',null,2),('beard_full','beard','Full beard','basic','E',null,3),
-- outfits
('out_tshirt','outfit','T-shirt','basic','E',null,1),('out_hoodie','outfit','Hoodie','basic','E',null,2),
('out_kurta','outfit','Kurta','basic','E',null,3),('out_shalwar','outfit','Shalwar kameez','basic','E',null,4),
('out_abaya','outfit','Abaya','basic','E',null,5),('out_tank','outfit','Gym tank','basic','E',null,6),
('out_track','outfit','Tracksuit','common','E',null,7),('out_waistcoat','outfit','Waistcoat','rare','D',null,8),
('out_coat','outfit','Hunter coat','rare','C',null,9),('out_armor','outfit','Shadow armour','epic','B',null,10),
-- outfit colours
('oc_white','outfit_color','White','basic','E','#E8ECF2',1),('oc_black','outfit_color','Black','basic','E','#22252E',2),
('oc_navy','outfit_color','Navy','basic','E','#1F3157',3),('oc_olive','outfit_color','Olive','basic','E','#4E5A2E',4),
('oc_maroon','outfit_color','Maroon','common','E','#6B1F2A',5),('oc_teal','outfit_color','Teal','common','E','#1D6E6A',6),
('oc_gold','outfit_color','Gold','rare','E','#C8A040',7),('oc_violet','outfit_color','Violet','epic','D','#6D3FD1',8),
-- headwear
('hw_none','headwear','None','basic','E',null,0),('hw_topi','headwear','Topi','basic','E',null,1),
('hw_hijab','headwear','Hijab','basic','E',null,2),('hw_cap','headwear','Cap','basic','E',null,3),
('hw_beanie','headwear','Beanie','common','E',null,4),('hw_hood','headwear','Hunter hood','rare','D',null,5),
-- auras (extra to the rank aura)
('aura_none','aura','Rank aura','basic','E',null,0),('aura_ember','aura','Ember aura','rare','D','#FF7A3D',1),
('aura_frost','aura','Frost aura','rare','D','#7FD8FF',2),('aura_void','aura','Void aura','epic','B','#9B5CFF',3),
-- backgrounds
('bg_night','background','Night','basic','E','#0E1324',0),('bg_city','background','City lights','common','E','#1B2142',1),
('bg_hills','background','Margalla dusk','common','E','#2A2140',2),('bg_gate','background','Open gate','rare','D','#10304A',3),
('bg_void','background','The void','epic','C','#160A2A',4),
-- frames
('frame_none','frame','No frame','basic','E',null,0),('frame_bronze','frame','Bronze frame','common','E','#B07A45',1),
('frame_silver','frame','Silver frame','rare','E','#C9D3DD',2),('frame_founder','frame','Founder frame','launch','E','#F5C451',3)
on conflict (code) do update set slot = excluded.slot, name = excluded.name, rarity = excluded.rarity,
  min_rank = excluded.min_rank, color = excluded.color, sort_order = excluded.sort_order;
