extends SceneTree
## Painted boards for shops whose real name nobody has mapped: only what they sell, in Hindi and English. -> assets/generated/shop_signs.png (4 x 12 boards of 512 x 128)
const T := ["किराना स्टोर|General Store", "Medical Store|दवाइयाँ", "मिष्ठान भण्डार|Sweets & Snacks", "Hardware & Paints|हार्डवेयर", "Mobile Repair|रिचार्ज", "सिलाई केन्द्र|Tailors", "फल सब्ज़ी|Fruits & Vegetables", "Electricals|बिजली का सामान",
	"चाय नाश्ता|Tea Stall", "शुद्ध शाकाहारी ढाबा|Pure Veg", "वस्त्र भण्डार|Cloth House", "Book Depot|कॉपी किताब", "Tyre & Puncture|पंचर", "Auto Parts|ऑटो पार्ट्स", "Photostat & Internet|फोटोस्टेट", "Beauty Parlour|ब्यूटी पार्लर",
	"Hair Salon|हेयर कटिंग", "खाद बीज भण्डार|Seeds & Fertiliser", "दूध दही पनीर|Dairy", "Bakery|बेकरी", "Furniture House|फर्नीचर", "बर्तन भण्डार|Steel Utensils", "Footwear|जूते चप्पल", "Jewellers|ज्वैलर्स",
	"Opticals|चश्मे", "सीमेंट सरिया|Building Material", "आटा चक्की|Flour Mill", "Two Wheeler Repair|मोटर साइकिल", "Momo & Chowmein|मोमो", "जूस कॉर्नर|Fresh Juice", "Coaching Classes|कोचिंग", "Property Dealer|प्लाट मकान",
	"Gift Corner|गिफ्ट", "Sports Goods|खेल का सामान", "Electronics|टीवी फ्रिज", "घड़ी साज़|Watch Repair", "Stationers|स्टेशनरी", "पान भण्डार|Cold Drinks", "Computer Centre|कम्प्यूटर", "Tent House|टेंट हाउस",
	"Paints & Sanitary|पेंट", "मसाला भण्डार|Spices", "Tiles & Marble|टाइल्स", "Dental Clinic|दंत चिकित्सा", "Pathology Lab|पैथोलॉजी", "Tour & Travels|टैक्सी बुकिंग", "Garments|रेडीमेड", "कृषि यंत्र|Farm Tools"]
const C := [[0xb3261e, 0xffffff], [0x0b6b3a, 0xffffff], [0xf2c21a, 0xa01414], [0x14408f, 0xffe25a], [0xffffff, 0xb01818], [0x2a2a6e, 0xffffff], [0xe8e2cf, 0x123c80], [0xd9641a, 0xffffff], [0x0f7a86, 0xffffff], [0xffe04a, 0x14408f], [0x7a1650, 0xffe9a8]]

func _init() -> void:
	var v := SubViewport.new()
	v.size = Vector2i(2048, 1536)
	v.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(v)
	var f := SystemFont.new()
	f.font_names = PackedStringArray(["Nirmala UI", "Arial"])
	f.font_weight = 700
	for i in T.size():
		var c: Array = C[(i * 7 + i / 5) % C.size()]
		var p := ColorRect.new()
		p.color = Color.hex(c[0] << 8 | 0xff)
		p.position = Vector2(i % 4 * 512, i / 4 * 128)
		p.size = Vector2(512, 128)
		p.clip_contents = true
		v.add_child(p)
		var b := ReferenceRect.new()
		b.editor_only = false
		b.border_width = 5
		b.border_color = Color.hex(c[1] << 8 | 0xff)
		b.position = Vector2(6, 6)
		b.size = Vector2(500, 116)
		p.add_child(b)
		var t: PackedStringArray = T[i].split("|")
		for k in t.size():
			var size := 58 if k == 0 else 28
			while f.get_string_size(t[k], HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > 460:
				size -= 2
			var l := Label.new()
			l.text = t[k]
			l.add_theme_font_override("font", f)
			l.add_theme_font_size_override("font_size", size)
			l.add_theme_color_override("font_color", Color.hex(c[1] << 8 | 0xff))
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			l.position = Vector2(10, 4 if k == 0 else 78)
			l.size = Vector2(492, 84 if k == 0 else 42)
			p.add_child(l)
	for i in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	v.get_texture().get_image().save_png("res://assets/generated/shop_signs.png")
	print("signs ", T.size())
	quit()
