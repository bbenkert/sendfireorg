# Script for populating the database, mirroring the Laravel DatabaseSeeder.
#
#     mix run priv/repo/seeds.exs
#
# Login credentials:
#   Admin:      admin@example.com / password
#   Supporter:  supporter@example.com / password
#   Missionary: missionary@example.com / password

alias Sendfire.Accounts.Organization
alias Sendfire.Accounts.User
alias Sendfire.Missions.MissionaryProfile
alias Sendfire.Missions.MissionaryUpdate
alias Sendfire.Prayers.PrayerRequest
alias Sendfire.Repo

import Ecto.Query

if Repo.aggregate(User, :count) > 0 do
  IO.puts("Database already seeded — skipping. (Run `mix ecto.reset` to reseed.)")
else
  IO.puts("🌱 Seeding the SendFire database...")

  now = DateTime.utc_now(:second)
  hashed_password = Bcrypt.hash_pwd_salt("password")

  rand = fn list -> Enum.random(list) end

  days_ago = fn max_days ->
    DateTime.add(now, -:rand.uniform(max_days), :day) |> DateTime.truncate(:second)
  end

  company_names = [
    "Global Hope Mission",
    "Living Water International",
    "Frontier Gospel Alliance",
    "Harvest Field Partners",
    "Light of Nations",
    "Kingdom Builders Network",
    "Word for the World",
    "Mercy Gate Ministries"
  ]

  countries = [
    "Kenya",
    "Thailand",
    "Brazil",
    "India",
    "Philippines",
    "Uganda",
    "Peru",
    "Indonesia",
    "Mexico",
    "Romania",
    "Cambodia",
    "Tanzania",
    "Nepal"
  ]

  cities = [
    "Nairobi",
    "Chiang Mai",
    "São Paulo",
    "Mumbai",
    "Manila",
    "Kampala",
    "Lima",
    "Jakarta",
    "Oaxaca",
    "Cluj-Napoca",
    "Phnom Penh",
    "Dodoma",
    "Kathmandu"
  ]

  ministry_focuses =
    ~w(evangelism church_planting education medical community_development youth women children)

  first_names =
    ~w(James Mary John Sarah David Anna Peter Ruth Daniel Grace Samuel Esther Mark Lydia Paul Hannah Andrew Naomi Philip Joanna Timothy Priscilla Silas Phoebe)

  last_names =
    ~w(Anderson Bennett Carter Davis Evans Foster Garcia Harris Iverson Johnson Kim Lopez Martin Nelson Olsen Parker Quinn Roberts Smith Turner)

  random_name = fn -> "#{Enum.random(first_names)} #{Enum.random(last_names)}" end

  lorem_sentences = [
    "We are seeing God move in remarkable ways among the people here.",
    "The local church continues to grow despite many challenges.",
    "Families are opening their homes for Bible studies each week.",
    "Please continue to lift up the leaders being trained this season.",
    "Doors are opening in villages that have never heard the Gospel.",
    "Our team is learning the language and building deep friendships.",
    "New believers are being discipled and baptized regularly.",
    "The community project has opened many doors for conversations."
  ]

  paragraphs = fn n ->
    Enum.map_join(1..n, "\n\n", fn _ ->
      Enum.map_join(1..3, " ", fn _ -> Enum.random(lorem_sentences) end)
    end)
  end

  # ── Organizations ──────────────────────────────────────────────────────────
  IO.puts("Creating organizations...")

  organizations =
    company_names
    |> Enum.with_index()
    |> Enum.map(fn {name, idx} ->
      Repo.insert!(%Organization{
        name: name,
        slug: Organization.slugify(name) <> "-#{idx}",
        contact_email: String.downcase(String.replace(name, " ", ".")) <> "@example.org",
        description: paragraphs.(2),
        status: "approved",
        approved_at: now,
        settings: %{
          "require_approval" => rand.([true, false]),
          "public_directory" => rand.([true, true, true, false]),
          "allow_direct_messages" => rand.([true, true, false])
        }
      })
    end)

  first_org = List.first(organizations)

  create_user = fn attrs ->
    defaults = %{
      hashed_password: hashed_password,
      confirmed_at: now,
      is_active: true,
      sign_in_count: 0
    }

    struct(User, Map.merge(defaults, attrs)) |> Repo.insert!()
  end

  # ── Admin ──────────────────────────────────────────────────────────────────
  IO.puts("Creating admin user...")

  create_user.(%{
    name: "Admin User",
    email: "admin@example.com",
    role: User.role_value(:admin),
    status: User.status_value(:approved),
    organization_id: first_org.id
  })

  # ── Supporters ─────────────────────────────────────────────────────────────
  IO.puts("Creating supporter accounts...")

  for i <- 1..15 do
    create_user.(%{
      name: random_name.(),
      email: "supporter#{i}@example.org",
      role: User.role_value(:supporter),
      status: User.status_value(:approved)
    })
  end

  create_user.(%{
    name: "Test Supporter",
    email: "supporter@example.com",
    role: User.role_value(:supporter),
    status: User.status_value(:approved)
  })

  # ── Organization admins ────────────────────────────────────────────────────
  IO.puts("Creating organization administrators...")

  organizations
  |> Enum.take(5)
  |> Enum.with_index()
  |> Enum.each(fn {org, i} ->
    create_user.(%{
      name: random_name.(),
      email: "orgadmin#{i + 1}@example.org",
      role: User.role_value(:organization_admin),
      status: User.status_value(:approved),
      organization_id: org.id
    })
  end)

  # ── Missionaries with profiles ─────────────────────────────────────────────
  IO.puts("Creating missionaries and their profiles...")

  missionaries =
    for i <- 1..12 do
      create_user.(%{
        name: random_name.(),
        email: "missionary#{i}@example.org",
        role: User.role_value(:missionary),
        status: User.status_value(:approved)
      })
    end

  test_missionary =
    create_user.(%{
      name: "Test Missionary",
      email: "missionary@example.com",
      role: User.role_value(:missionary),
      status: User.status_value(:approved)
    })

  missionaries = missionaries ++ [test_missionary]

  IO.puts("Creating missionary profiles...")

  profiles =
    missionaries
    |> Enum.with_index()
    |> Enum.map(fn {user, idx} ->
      org = Enum.random(organizations)
      country_idx = rem(idx, length(countries))

      Repo.insert!(%MissionaryProfile{
        user_id: user.id,
        organization_id: org.id,
        bio: paragraphs.(3),
        ministry_focus: Enum.random(ministry_focuses),
        country: Enum.at(countries, country_idx),
        city: Enum.at(cities, country_idx),
        giving_links: "https://give.example.org/#{idx}",
        website_url: "https://example.org/missionary-#{idx}",
        social_media_links: "https://social.example.org/missionary-#{idx}",
        started_ministry_at: Date.add(Date.utc_today(), -:rand.uniform(3650) - 365),
        ministry_description: paragraphs.(2),
        accepting_messages: rand.([true, true, true, true, false]),
        slug: "missionary-#{idx}-#{user.id}",
        sensitive_flag: rand.([false, false, false, false, true]),
        public_profile_level: :rand.uniform(4) - 1,
        pseudonym: if(rand.([true, false, false]), do: random_name.(), else: nil),
        public_region: if(rand.([true, false]), do: "Southeast Asia", else: nil),
        safety_options: %{
          "hide_location" => rand.([true, false, false]),
          "use_pseudonym" => rand.([true, false, false, false]),
          "approval_required" => rand.([true, false])
        },
        safety_mode: MissionaryProfile.safety_mode_public(),
        organization_verification_status: "pending"
      })
    end)

  # ── Pending missionaries ───────────────────────────────────────────────────
  IO.puts("Creating pending missionary applications...")

  for i <- 1..5 do
    user =
      create_user.(%{
        name: random_name.(),
        email: "pending-missionary#{i}@example.org",
        role: User.role_value(:missionary),
        status: User.status_value(:pending),
        is_active: false
      })

    Repo.insert!(%MissionaryProfile{
      user_id: user.id,
      organization_id: Enum.random(organizations).id,
      bio: paragraphs.(3),
      ministry_focus: Enum.random(ministry_focuses),
      country: Enum.random(countries),
      city: Enum.random(cities),
      accepting_messages: false,
      slug: "pending-missionary-#{i}-#{user.id}",
      public_profile_level: 0,
      safety_mode: MissionaryProfile.safety_mode_public(),
      organization_verification_status: "pending"
    })
  end

  # ── Prayer requests ────────────────────────────────────────────────────────
  IO.puts("Creating prayer requests...")

  prayer_titles = [
    "Pray for safe travels",
    "Health and healing needed",
    "Visa renewal process",
    "Language learning progress",
    "New church plant",
    "Community outreach event",
    "Medical mission trip",
    "Children's ministry growth",
    "Financial support needed",
    "Cultural adaptation",
    "Team unity and peace",
    "Government permissions",
    "Translation work",
    "Bible distribution",
    "Youth ministry expansion",
    "Women's group meetings",
    "Clean water project",
    "Educational programs",
    "Orphanage support",
    "Persecution concerns"
  ]

  prayer_tags = ~w(health travel ministry family community government resources spiritual safety)

  for profile <- profiles do
    for _ <- 1..(:rand.uniform(4) + 1) do
      Repo.insert!(%PrayerRequest{
        missionary_profile_id: profile.id,
        title: Enum.random(prayer_titles),
        body: paragraphs.(:rand.uniform(3) + 1),
        tags: Enum.take_random(prayer_tags, :rand.uniform(3)),
        # Mostly open, some answered (mirrors the seeder's stated intent)
        status: rand.([0, 0, 0, 1]),
        urgency: rand.([0, 0, 1, 1, 2]),
        visibility: "public",
        published_at: days_ago.(180)
      })
    end
  end

  # ── Missionary updates ─────────────────────────────────────────────────────
  IO.puts("Creating missionary updates...")

  update_titles = [
    "Monthly Ministry Update",
    "Praise Report: New Believers",
    "Medical Mission Trip Report",
    "Language Learning Milestone",
    "Church Planting Progress",
    "Community Outreach Success",
    "Prayer Request Answered",
    "Team Member Spotlight",
    "Cultural Festival Participation",
    "Bible Translation Update",
    "Youth Ministry Growth",
    "Women's Conference Report",
    "Construction Project Complete",
    "Educational Program Launch",
    "Holiday Celebration with Community",
    "Emergency Response Update",
    "Partnership Announcement",
    "Fundraising Goal Reached",
    "New Ministry Location",
    "Spiritual Breakthrough Story"
  ]

  for profile <- profiles do
    for _ <- 1..(:rand.uniform(6) + 2) do
      Repo.insert!(%MissionaryUpdate{
        user_id: profile.user_id,
        title: Enum.random(update_titles),
        content: paragraphs.(:rand.uniform(3) + 1),
        update_type: rand.([0, 1, 2, 3, 4]),
        status: MissionaryUpdate.status_published(),
        is_urgent: rand.([false, false, false, false, false, false, false, false, false, true]),
        tags: if(rand.([true, true, false]), do: "ministry, update", else: nil),
        published_at: days_ago.(365),
        visibility: rand.([0, 1, 1, 1])
      })
    end
  end

  IO.puts("✅ Database seeding completed successfully!")
  IO.puts("")
  IO.puts("🔑 Login credentials:")
  IO.puts("Admin: admin@example.com / password")
  IO.puts("Supporter: supporter@example.com / password")
  IO.puts("Missionary: missionary@example.com / password")
  IO.puts("")
  IO.puts("📊 Summary:")
  IO.puts("- Organizations: #{length(organizations)}")
  IO.puts("- Total Users: #{Repo.aggregate(User, :count)}")
  IO.puts("- Missionaries: #{Repo.aggregate(from(u in User, where: u.role == 1), :count)}")
  IO.puts("- Supporters: #{Repo.aggregate(from(u in User, where: u.role == 0), :count)}")
  IO.puts("- Prayer Requests: #{Repo.aggregate(PrayerRequest, :count)}")
  IO.puts("- Missionary Updates: #{Repo.aggregate(MissionaryUpdate, :count)}")
end
