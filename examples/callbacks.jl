using MakieControlPlots

# Three user buttons at the right side of the window; each click shows a
# different pair of plots in the same window.

t = 0:0.02:10
n = length(t)

# Each function redraws the window `fig="callbacks"`. It must pass the same
# buttons again, otherwise the redrawn window has no user buttons.
show1() = plotx(t, sin.(t), cos.(t); ylabels=["sin", "cos"],
                title="sin and cos", fig="callbacks", disp=true, callbacks=buttons)
# New random data on each click, so you can see that the button works. The
# sleep stands for a slow computation; the button is marked as slow (third
# tuple element `true` below), so the mouse cursor is an hourglass meanwhile.
function show2()
    sleep(1)
    plotx(t, rand(n), rand(n); ylabels=["rand 1", "rand 2"],
          title="random numbers", fig="callbacks", disp=true, callbacks=buttons)
end
show3() = plotx(t, sin.(2t), 0.1 .* t; ylabels=["sin(2t)", "ramp"],
                title="sin(2t) and ramp", fig="callbacks", disp=true, callbacks=buttons)

buttons = [("sin, cos", show1), ("rand, rand", show2, true),
           ("sin(2t), ramp", show3)]

show1()
nothing
