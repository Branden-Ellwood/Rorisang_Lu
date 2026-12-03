-- SAMPLE DATA for demos only. Delete these products (from the admin page) before launch.
-- Photos are empty on purpose: the site shows a silhouette until real photos are uploaded.

insert into public.products (id, name, category, price, tag, description, hue, fig, sort_order) values
 ('00000000-0000-4000-8000-000000000001','Angelo Hat','Hats',650,'New','A paperboy silhouette refined for a modern wardrobe. Structured, soft, and made to finish a look without taking it over.','#7A1F3D','hat',1),
 ('00000000-0000-4000-8000-000000000002','Bang Sang Statement Bag','Bags',1450,'New','From The Bang Sang collection by Is It Sang? Designed for the woman who doesn''t believe in entering a room quietly.','#B8862B','bag',2),
 ('00000000-0000-4000-8000-000000000003','Masaai Sugar Dress','Womenswear',3800,'','Luminous sugar-pink satin with sculptural cut-outs and a sweeping train that turns every movement into a moment.','#D4537E','dress',3),
 ('00000000-0000-4000-8000-000000000004','Platinum Muse Gown','Womenswear',5200,'Runway','Flowing sage green with a long, fluid line. Shown on the runway and now available made to order.','#5C7A62','gown',4),
 ('00000000-0000-4000-8000-000000000005','Noir Sculpted Handbag','Handbags',1950,'','A structured top-handle bag with a clean, architectural shape. Fits a tablet, phone and the essentials.','#2F2A2D','handbag',5),
 ('00000000-0000-4000-8000-000000000006','Silver Blue Couture Dress','Womenswear',4600,'Runway','Deep blue couture with silver-accented detailing, cut for the runway and worn well off it.','#2E5FA8','dress',6),
 ('00000000-0000-4000-8000-000000000007','Angelo Hat in Ink','Hats',650,'','The Angelo in a deep ink tone. Same paperboy shape, quieter attitude.','#1E1B1D','hat',7),
 ('00000000-0000-4000-8000-000000000008','Bang Sang Mini','Bags',1150,'New','The Bang Sang scaled down for evenings. Small enough to carry, loud enough to be noticed.','#8C2E4F','bag',8);

insert into public.product_variants (product_id, size, colour, colour_hex, stock) values
 ('00000000-0000-4000-8000-000000000001','S','Burgundy','#7A1F3D',5),
 ('00000000-0000-4000-8000-000000000001','M','Burgundy','#7A1F3D',3),
 ('00000000-0000-4000-8000-000000000001','L','Burgundy','#7A1F3D',0),
 ('00000000-0000-4000-8000-000000000001','S','Ink','#1E1B1D',2),
 ('00000000-0000-4000-8000-000000000001','M','Ink','#1E1B1D',4),
 ('00000000-0000-4000-8000-000000000001','L','Ink','#1E1B1D',2),
 ('00000000-0000-4000-8000-000000000002','One size','','',6),
 ('00000000-0000-4000-8000-000000000003','XS','','',2),
 ('00000000-0000-4000-8000-000000000003','S','','',4),
 ('00000000-0000-4000-8000-000000000003','M','','',5),
 ('00000000-0000-4000-8000-000000000003','L','','',3),
 ('00000000-0000-4000-8000-000000000003','XL','','',0),
 ('00000000-0000-4000-8000-000000000004','XS','','',1),
 ('00000000-0000-4000-8000-000000000004','S','','',2),
 ('00000000-0000-4000-8000-000000000004','M','','',2),
 ('00000000-0000-4000-8000-000000000004','L','','',1),
 ('00000000-0000-4000-8000-000000000005','One size','','',4),
 ('00000000-0000-4000-8000-000000000006','XS','','',0),
 ('00000000-0000-4000-8000-000000000006','S','','',2),
 ('00000000-0000-4000-8000-000000000006','M','','',2),
 ('00000000-0000-4000-8000-000000000006','L','','',1),
 ('00000000-0000-4000-8000-000000000007','S','','',3),
 ('00000000-0000-4000-8000-000000000007','M','','',4),
 ('00000000-0000-4000-8000-000000000007','L','','',2),
 ('00000000-0000-4000-8000-000000000008','One size','','',2);
