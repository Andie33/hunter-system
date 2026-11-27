-- Islamabad + its areas/sectors. Edit this list to add/rename areas.
insert into public.cities (name, timezone) values ('Islamabad', 'Asia/Karachi')
on conflict (name) do nothing;

insert into public.areas (city_id, name, sort_order)
select c.id, a.name, a.ord
from public.cities c,
     unnest(array[
       'B-17','D-12','E-7','E-11','F-6','F-7','F-8','F-10','F-11',
       'G-6','G-7','G-8','G-9','G-10','G-11','G-12','G-13',
       'H-8','H-12','I-8','I-10',
       'Bahria Town','DHA','Gulberg','PWD','Other'
     ]) with ordinality as a(name, ord)
where c.name = 'Islamabad'
on conflict (city_id, name) do nothing;
