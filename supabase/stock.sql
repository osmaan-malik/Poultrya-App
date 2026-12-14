-- Stock module. Run once in Supabase SQL Editor (after schema.sql).
create table suppliers (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  phone text,
  opening numeric not null default 0,      -- amount we already owe them at start
  created_at timestamptz default now()
);

-- kind 'buy'  = chicken bought from a supplier/farm (weight x rate), paid = cash given
-- kind 'waste'= shrinkage / dead / spoiled stock (weight only)
create table purchases (
  id uuid primary key default gen_random_uuid(),
  date date not null,
  kind text not null default 'buy' check (kind in ('buy','waste')),
  supplier_id uuid references suppliers(id) on delete cascade,
  weight numeric not null default 0,
  rate numeric not null default 0,
  amount numeric not null default 0,
  paid numeric not null default 0,
  note text,
  created_at timestamptz default now()
);
create index on purchases(date);
create index on purchases(supplier_id);

alter table suppliers enable row level security;
alter table purchases enable row level security;

create view supplier_balances with (security_invoker = true) as
select s.*, s.opening + coalesce(sum(p.amount - p.paid), 0) as balance
from suppliers s left join purchases p on p.supplier_id = s.id
group by s.id;

create view stock_daily with (security_invoker = true) as
select d.date,
       coalesce(p.bought, 0) as bought, coalesce(p.bought_amt, 0) as bought_amt, coalesce(p.waste, 0) as waste,
       coalesce(s.sold, 0) as sold, coalesce(s.sold_amt, 0) as sold_amt
from (select date from purchases union select date from bills) d
left join (select date,
                  sum(weight) filter (where kind = 'buy') as bought,
                  sum(amount) filter (where kind = 'buy') as bought_amt,
                  sum(weight) filter (where kind = 'waste') as waste
           from purchases group by date) p on p.date = d.date
left join (select date, sum(weight) as sold, sum(amount) as sold_amt from bills group by date) s on s.date = d.date;

grant select, insert, update, delete on suppliers, purchases to service_role;
grant select on supplier_balances, stock_daily to service_role;
revoke all on suppliers, purchases, supplier_balances, stock_daily from anon, authenticated;
