# Minitest 6 no longer ships Object#stub.
module StubMethod
  def stub_method(target, method, replacement)
    original = target.method(method)
    target.define_singleton_method(method, replacement)
    yield
  ensure
    target.define_singleton_method(method, original)
  end
end
