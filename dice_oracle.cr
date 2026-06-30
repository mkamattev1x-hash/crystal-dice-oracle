struct DiceExpression
  getter count, sides, modifier

  def initialize(@count : Int32, @sides : Int32, @modifier : Int32)
  end

  def self.parse(text : String) : DiceExpression
    match = text.strip.match(/\A(\d*)d(\d+)([+-]\d+)?\z/i)
    raise ArgumentError.new("expected notation like 2d6+3") unless match

    count = match[1].empty? ? 1 : match[1].to_i
    sides = match[2].to_i
    modifier = match[3]?.try(&.to_i) || 0

    raise ArgumentError.new("dice count must be between 1 and 100") unless (1..100).includes?(count)
    raise ArgumentError.new("die sides must be between 2 and 1000") unless (2..1000).includes?(sides)

    new(count, sides, modifier)
  end

  def minimum : Int32
    @count + @modifier
  end

  def maximum : Int32
    @count * @sides + @modifier
  end

  def average : Float64
    @count * (@sides + 1) / 2.0 + @modifier
  end

  def label : String
    suffix = @modifier.zero? ? "" : (@modifier > 0 ? "+#{@modifier}" : @modifier.to_s)
    "#{@count}d#{@sides}#{suffix}"
  end
end

class OracleRng
  MASK = 0x7fffffff_u64

  def initialize(seed : UInt64)
    @state = seed & MASK
    @state = 1_u64 if @state.zero?
  end

  def roll(sides : Int32) : Int32
    @state = (1103515245_u64 &* @state &+ 12345_u64) & MASK
    ((@state % sides) + 1).to_i
  end
end

class DiceOracle
  DEFAULT_ROLLS = 12
  DEFAULT_SEED = 20260630_u64

  def initialize(@expr : DiceExpression, @seed : UInt64, @rolls : Int32)
  end

  def run
    rng = OracleRng.new(@seed)
    totals = Array(Int32).new(@rolls) { roll_once(rng) }
    distribution = exact_distribution

    puts "Crystal Dice Oracle"
    puts "notation: #{@expr.label}"
    puts "seed: #{@seed}, rolls: #{@rolls}"
    puts
    puts "rolls: #{totals.join(", ")}"
    puts "range: #{@expr.minimum}..#{@expr.maximum}, average: #{format("%.2f", @expr.average)}"
    puts
    puts "distribution hints:"
    print_distribution(distribution)
  end

  private def roll_once(rng : OracleRng) : Int32
    total = @expr.modifier
    @expr.count.times { total += rng.roll(@expr.sides) }
    total
  end

  private def exact_distribution : Hash(Int32, Int64)
    counts = {0 => 1_i64}
    @expr.count.times do
      next_counts = Hash(Int32, Int64).new(0_i64)
      counts.each do |sum, ways|
        1.upto(@expr.sides) { |face| next_counts[sum + face] += ways }
      end
      counts = next_counts
    end

    shifted = Hash(Int32, Int64).new(0_i64)
    counts.each { |sum, ways| shifted[sum + @expr.modifier] = ways }
    shifted
  end

  private def print_distribution(distribution : Hash(Int32, Int64))
    total_ways = distribution.values.sum
    peak = distribution.values.max
    distribution.keys.sort.each do |score|
      ways = distribution[score]
      percent = ways * 100.0 / total_ways
      bar_width = {1, (ways * 24 / peak).to_i}.max
      bar = "#" * bar_width
      puts "#{score.to_s.rjust(4)} | #{bar.ljust(24)} #{format("%5.2f", percent)}%"
    end
  end

  def self.from_args(args : Array(String)) : DiceOracle
    usage = "usage: crystal dice_oracle.cr -- 2d6+3 [--seed 42] [--rolls 8]"
    notation = args.find { |arg| !arg.starts_with?("--") }
    raise ArgumentError.new(usage) unless notation

    seed = option(args, "--seed").try(&.to_u64) || DEFAULT_SEED
    rolls = option(args, "--rolls").try(&.to_i) || DEFAULT_ROLLS
    raise ArgumentError.new("rolls must be between 1 and 200") unless (1..200).includes?(rolls)

    new(DiceExpression.parse(notation), seed, rolls)
  end

  private def self.option(args : Array(String), name : String) : String?
    index = args.index(name)
    index && args[index + 1]?
  end
end

begin
  DiceOracle.from_args(ARGV).run
rescue ex : ArgumentError
  STDERR.puts "error: #{ex.message}"
  exit 1
end
