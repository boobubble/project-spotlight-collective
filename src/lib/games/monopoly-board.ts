// TurnUp pinned source: presentation-only board data; no engine or RNG in browser.
export const MONOPOLY_BOARD: {
  name: string;
  type: string;
  group?: string;
  price?: number;
  rent?: number[];
  houseCost?: number;
  mortgageValue?: number;
}[] = [
  { name: "START", type: "go" }, // 0
  {
    name: "Salvador",
    type: "property",
    group: "brazil",
    price: 60,
    rent: [2, 10, 30, 90, 160, 250],
    houseCost: 50,
    mortgageValue: 30,
  }, // 1
  { name: "Treasure", type: "community_chest" }, // 2
  {
    name: "Rio",
    type: "property",
    group: "brazil",
    price: 60,
    rent: [4, 20, 60, 180, 320, 450],
    houseCost: 50,
    mortgageValue: 30,
  }, // 3
  { name: "Earnings Tax", type: "tax", price: 200 }, // 4
  {
    name: "Tel Aviv",
    type: "property",
    group: "israel",
    price: 100,
    rent: [6, 30, 90, 270, 400, 550],
    houseCost: 50,
    mortgageValue: 50,
  }, // 5
  { name: "TLV Airport", type: "railroad", price: 200, mortgageValue: 100 }, // 6
  {
    name: "Haifa",
    type: "property",
    group: "israel",
    price: 100,
    rent: [6, 30, 90, 270, 400, 550],
    houseCost: 50,
    mortgageValue: 50,
  }, // 7
  {
    name: "Jerusalem",
    type: "property",
    group: "israel",
    price: 110,
    rent: [8, 40, 100, 300, 450, 600],
    houseCost: 50,
    mortgageValue: 55,
  }, // 8
  { name: "Surprise", type: "chance" }, // 9
  {
    name: "Mumbai",
    type: "property",
    group: "india",
    price: 120,
    rent: [8, 45, 120, 350, 500, 650],
    houseCost: 100,
    mortgageValue: 60,
  }, // 10
  {
    name: "New Delhi",
    type: "property",
    group: "india",
    price: 130,
    rent: [10, 45, 130, 400, 575, 700],
    houseCost: 100,
    mortgageValue: 65,
  }, // 11
  { name: "In Prison / Passing by", type: "jail" }, // 12
  {
    name: "Venice",
    type: "property",
    group: "italy",
    price: 140,
    rent: [10, 50, 150, 450, 625, 750],
    houseCost: 100,
    mortgageValue: 70,
  }, // 13
  {
    name: "Bologna",
    type: "property",
    group: "italy",
    price: 140,
    rent: [10, 50, 150, 450, 625, 750],
    houseCost: 100,
    mortgageValue: 70,
  }, // 14
  { name: "Power Company", type: "utility", price: 150, mortgageValue: 75 }, // 15
  {
    name: "Milan",
    type: "property",
    group: "italy",
    price: 160,
    rent: [12, 60, 180, 500, 700, 900],
    houseCost: 100,
    mortgageValue: 80,
  }, // 16
  {
    name: "Rome",
    type: "property",
    group: "italy",
    price: 160,
    rent: [12, 60, 180, 500, 700, 900],
    houseCost: 100,
    mortgageValue: 80,
  }, // 17
  { name: "MUC Airport", type: "railroad", price: 200, mortgageValue: 100 }, // 18
  {
    name: "Frankfurt",
    type: "property",
    group: "germany",
    price: 180,
    rent: [14, 70, 200, 550, 750, 950],
    houseCost: 100,
    mortgageValue: 90,
  }, // 19
  { name: "Treasure", type: "community_chest" }, // 20
  {
    name: "Munich",
    type: "property",
    group: "germany",
    price: 180,
    rent: [14, 70, 200, 550, 750, 950],
    houseCost: 100,
    mortgageValue: 90,
  }, // 21
  { name: "Gas Company", type: "utility", price: 150, mortgageValue: 75 }, // 22
  {
    name: "Berlin",
    type: "property",
    group: "germany",
    price: 200,
    rent: [16, 80, 220, 600, 800, 1000],
    houseCost: 100,
    mortgageValue: 100,
  }, // 23
  { name: "Vacation", type: "free_parking" }, // 24
  {
    name: "Shenzhen",
    type: "property",
    group: "china",
    price: 220,
    rent: [18, 90, 250, 700, 875, 1050],
    houseCost: 150,
    mortgageValue: 110,
  }, // 25
  { name: "Surprise", type: "chance" }, // 26
  {
    name: "Beijing",
    type: "property",
    group: "china",
    price: 220,
    rent: [18, 90, 250, 700, 875, 1050],
    houseCost: 150,
    mortgageValue: 110,
  }, // 27
  { name: "Treasure", type: "community_chest" }, // 28
  {
    name: "Shanghai",
    type: "property",
    group: "china",
    price: 240,
    rent: [20, 100, 300, 750, 925, 1100],
    houseCost: 150,
    mortgageValue: 120,
  }, // 29
  { name: "CDG Airport", type: "railroad", price: 200, mortgageValue: 100 }, // 30
  {
    name: "Toulouse",
    type: "property",
    group: "france",
    price: 260,
    rent: [22, 110, 330, 800, 975, 1150],
    houseCost: 150,
    mortgageValue: 130,
  }, // 31
  {
    name: "Paris",
    type: "property",
    group: "france",
    price: 260,
    rent: [22, 110, 330, 800, 975, 1150],
    houseCost: 150,
    mortgageValue: 130,
  }, // 32
  { name: "Water Company", type: "utility", price: 150, mortgageValue: 75 }, // 33
  {
    name: "Yokohama",
    type: "property",
    group: "japan",
    price: 280,
    rent: [24, 120, 360, 850, 1025, 1200],
    houseCost: 150,
    mortgageValue: 140,
  }, // 34
  {
    name: "Tokyo",
    type: "property",
    group: "japan",
    price: 280,
    rent: [24, 120, 360, 850, 1025, 1200],
    houseCost: 150,
    mortgageValue: 140,
  }, // 35
  { name: "Go to prison", type: "go_to_jail" }, // 36
  {
    name: "Liverpool",
    type: "property",
    group: "united-kingdom",
    price: 300,
    rent: [26, 130, 390, 900, 1100, 1275],
    houseCost: 200,
    mortgageValue: 150,
  }, // 37
  {
    name: "Manchester",
    type: "property",
    group: "united-kingdom",
    price: 300,
    rent: [26, 130, 390, 900, 1100, 1275],
    houseCost: 200,
    mortgageValue: 150,
  }, // 38
  { name: "Treasure", type: "community_chest" }, // 39
  {
    name: "Birmingham",
    type: "property",
    group: "united-kingdom",
    price: 320,
    rent: [28, 150, 450, 1000, 1200, 1400],
    houseCost: 200,
    mortgageValue: 160,
  }, // 40
  {
    name: "London",
    type: "property",
    group: "united-kingdom",
    price: 320,
    rent: [28, 150, 450, 1000, 1200, 1400],
    houseCost: 200,
    mortgageValue: 160,
  }, // 41
  { name: "JFK Airport", type: "railroad", price: 200, mortgageValue: 100 }, // 42
  {
    name: "Los Angeles",
    type: "property",
    group: "united-states-of-america",
    price: 350,
    rent: [35, 175, 500, 1100, 1300, 1500],
    houseCost: 200,
    mortgageValue: 175,
  }, // 43
  { name: "Surprise", type: "chance" }, // 44
  {
    name: "San Francisco",
    type: "property",
    group: "united-states-of-america",
    price: 360,
    rent: [40, 180, 540, 1200, 1450, 1675],
    houseCost: 200,
    mortgageValue: 180,
  }, // 45
  { name: "Premium Tax", type: "tax", price: 75 }, // 46
  {
    name: "New York",
    type: "property",
    group: "united-states-of-america",
    price: 400,
    rent: [50, 200, 600, 1400, 1700, 2000],
    houseCost: 200,
    mortgageValue: 200,
  }, // 47
];
